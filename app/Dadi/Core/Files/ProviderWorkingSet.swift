import Foundation
import os

/// Where the working set reads a folder's entries from: Nas, or a stand-in in tests.
protocol FolderListing: Sendable {
    /// The entries of the folder at `path`, symlinks left out.
    func entries(of path: String) async throws -> [ProviderEntry]
}

/// The folders the system has listed and what they held, kept so a later listing can be told from the last as changes. Nas
/// only signals that something changed, never what, so the changes are found by listing the tracked folders again and
/// comparing. A sync anchor names the state the system has seen: it moves only when changes are handed out, and an anchor
/// from any other state is expired, which makes the system enumerate again.
actor ProviderWorkingSet {
    /// Why the system's anchor is no longer this working set's.
    struct AnchorExpired: Error {}

    private struct State: Codable {
        /// Names this state's history, so an anchor from before the state was lost expires.
        var token = UUID().uuidString
        var counter = 1
        /// The tracked folders, least recently listed first.
        var order: [String] = []
        var folders: [String: [ProviderEntry]] = [:]
        /// What changed since the last hand-out and is not in a folder's difference: a listing that disagreed with what the
        /// system knew, and the contents of what the phone itself moved or removed.
        var pending = ProviderChanges()
    }

    /// The most folders tracked; the longest unlisted is dropped.
    static let folderLimit = 64
    /// How many times a refresh starts over when the phone's own writes changed the state while it listed.
    private static let attempts = 3

    private static let log = Logger(subsystem: "com.dadi.khisso", category: "files")

    private let source: any FolderListing
    private let file: URL?
    private var state: State
    private var generation = 0

    /// A working set over `source`, kept in `file` between runs (memory only when nil). A state that cannot be read starts
    /// over, logged, and the system enumerates again.
    init(source: any FolderListing, file: URL?) {
        self.source = source
        self.file = file
        var loaded = State()
        if let file, FileManager.default.fileExists(atPath: file.path(percentEncoded: false)) {
            do {
                loaded = try JSONDecoder().decode(State.self, from: Data(contentsOf: file))
            } catch {
                Self.log.error("code=files_state_unreadable \(error.localizedDescription, privacy: .public)")
            }
        }
        state = loaded
    }

    /// The anchor of the state the system has seen.
    var anchor: Data { Data("\(state.token):\(state.counter)".utf8) }

    /// Every tracked entry, folders first and then by name, for a system that asks for the working set whole.
    var entries: [ProviderEntry] {
        Array(Set(state.folders.values.joined())).sorted { ($0.kind == .folder ? 0 : 1, $0.path) < ($1.kind == .folder ? 0 : 1, $1.path) }
    }

    /// Records a listing the system just received for `folder`. What it differs from the last listing is kept as pending, so
    /// the system hears of an entry the new listing no longer has.
    func observe(folder: String, entries: [ProviderEntry]) {
        if let old = state.folders[folder] {
            state.pending.absorb(ProviderChanges.between(old, entries))
        }
        state.folders[folder] = entries
        state.order.removeAll { $0 == folder }
        state.order.append(folder)
        while state.order.count > Self.folderLimit {
            let dropped = state.order.removeFirst()
            state.folders[dropped] = nil
        }
        generation += 1
        save()
    }

    /// Records a write the phone made itself, so it does not come back as a change: `removed` paths (a deleted or moved item,
    /// whose contents are gone with it) leave the tracked folders and are reported as deleted, and `added` entries enter the
    /// folder they are in when that is tracked.
    func applied(removed: [String], added: [ProviderEntry]) {
        for path in removed {
            var gone = ProviderChanges(updated: [], deleted: [path])
            for folder in state.order where ProviderIdentity.isInside(folder, folder: path) {
                gone.deleted += (state.folders[folder] ?? []).map(\.path)
                state.folders[folder] = nil
            }
            let tracked = state.folders
            state.order.removeAll { tracked[$0] == nil }
            let parent = ProviderIdentity.parent(of: path)
            state.folders[parent]?.removeAll { $0.path == path }
            state.pending.absorb(gone)
        }
        for entry in added {
            let parent = ProviderIdentity.parent(of: entry.path)
            guard state.folders[parent] != nil else { continue }
            state.folders[parent]?.removeAll { $0.path == entry.path }
            state.folders[parent]?.append(entry)
            state.pending.updated.removeAll { $0.path == entry.path }
            state.pending.deleted.removeAll { $0 == entry.path }
        }
        generation += 1
        save()
    }

    /// Whether `changes(since:)` would hand out anything now.
    func hasChanges() async throws -> Bool {
        let found = try await refreshed()
        return !found.changes.isEmpty || !state.pending.isEmpty
    }

    /// The changes since `anchor` and the anchor after them (the same one when nothing changed). Throws `AnchorExpired` for an
    /// anchor that is not the current one.
    func changes(since anchor: Data) async throws -> (changes: ProviderChanges, anchor: Data) {
        guard anchor == self.anchor else { throw AnchorExpired() }
        let found = try await refreshed()
        var changes = state.pending
        changes.absorb(found.changes)
        guard !changes.isEmpty else { return (changes, self.anchor) }
        state.folders = found.folders
        state.order = found.order
        state.pending = ProviderChanges()
        state.counter += 1
        generation += 1
        save()
        return (changes, self.anchor)
    }

    /// Lists every tracked folder again and compares it with the last listing. A folder that is gone, and every tracked
    /// folder inside it, loses its entries.
    private func refreshed() async throws -> (changes: ProviderChanges, folders: [String: [ProviderEntry]], order: [String]) {
        var found = try await listing()
        for _ in 1..<Self.attempts where found.generation != generation { found = try await listing() }
        if found.generation != generation { Self.log.notice("code=files_refresh_raced") }
        return (found.changes, found.folders, found.order)
    }

    private func listing() async throws -> (changes: ProviderChanges, folders: [String: [ProviderEntry]], order: [String], generation: Int) {
        let started = generation
        let order = state.order
        var listed: [String: [ProviderEntry]] = [:]
        var gone: Set<String> = []
        for folder in order {
            do {
                listed[folder] = try await source.entries(of: folder)
            } catch where ProviderFailure.isGone(error) {
                gone.insert(folder)
            }
        }
        for folder in order where gone.contains(where: { ProviderIdentity.isInside(folder, folder: $0) }) { gone.insert(folder) }
        var changes = ProviderChanges()
        var folders: [String: [ProviderEntry]] = [:]
        var kept: [String] = []
        for folder in order {
            let old = state.folders[folder] ?? []
            if gone.contains(folder) {
                changes.absorb(ProviderChanges(updated: [], deleted: old.map(\.path)))
            } else if let new = listed[folder] {
                changes.absorb(ProviderChanges.between(old, new))
                folders[folder] = new
                kept.append(folder)
            }
        }
        return (changes, folders, kept, started)
    }

    private func save() {
        guard let file else { return }
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(state).write(to: file, options: .atomic)
        } catch {
            Self.log.error("code=files_state_not_saved \(error.localizedDescription, privacy: .public)")
        }
    }
}
