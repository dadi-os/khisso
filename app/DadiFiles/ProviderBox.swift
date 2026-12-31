@preconcurrency import FileProvider
import Foundation
import UniformTypeIdentifiers
import os

/// What the extension does against Nas for one domain: reading and writing the box's files, and keeping the working set in step.
/// The phone reaches Nas at its address on dadi over the device VPN, with a plain session, because the in-app node exists only
/// in the app's process. Each failure is logged under a stable code and handed to the system as the File Provider error that
/// makes it do the right thing (`ProviderFailure`).
final class ProviderBox: Sendable {
    static let log = Logger(subsystem: "com.dadi.khisso", category: "files")

    /// The largest file whose contents can be replaced: Nas takes a replacement inside one request, and an extension has little
    /// memory.
    static let replaceLimit: Int64 = 8 << 20
    /// The largest file Nas accepts as a new upload.
    static let uploadLimit: Int64 = 200 << 20
    /// How often the box is read again for changes while the extension runs.
    static let pollInterval: Duration = .seconds(30)

    let nas = NasClient(session: URLSession(configuration: .ephemeral))
    let workingSet: ProviderWorkingSet
    private let manager: NSFileProviderManager?
    private let watching = OSAllocatedUnfairLock<[Task<Void, Never>]>(initialState: [])
    private let lastFailure = OSAllocatedUnfairLock<String?>(initialState: nil)

    init(domain: NSFileProviderDomain) {
        manager = NSFileProviderManager(for: domain)
        let folder = URL.applicationSupportDirectory.appending(path: "files", directoryHint: .isDirectory)
        workingSet = ProviderWorkingSet(source: nas, file: folder.appending(path: "\(domain.identifier.rawValue).json", directoryHint: .notDirectory))
    }

    /// Logs a failed `operation` on `path` and returns what the system is told.
    func failed(_ operation: String, _ path: String?, _ error: Error) -> Error {
        let outcome = ProviderFailure.outcome(for: error)
        if error is CancellationError || (error as? URLError)?.code == .cancelled {
            Self.log.notice("code=files_cancelled op=\(operation, privacy: .public)")
        } else {
            Self.log.error("code=\(outcome.log, privacy: .public) op=\(operation, privacy: .public) path=\(path ?? "", privacy: .private) \(error.localizedDescription, privacy: .public)")
        }
        return ProviderFailure.error(for: error)
    }

    // MARK: Reading

    /// The entry at `path`, or nil when there is none.
    func existing(_ path: String) async throws -> ProviderEntry? {
        do {
            return ProviderEntry(try await nas.stat(path))
        } catch let error as ServiceError where error.status == 404 {
            return nil
        }
    }

    /// The entry at `path`; a missing one, or a symlink, is `noSuchItem`.
    func entry(at path: String) async throws -> ProviderEntry {
        if path == FileLink.home { return .home }
        guard let entry = try await existing(path) else { throw NSFileProviderError(.noSuchItem) }
        return entry
    }

    /// The entries of the folder at `path`, which the working set then holds as what the system was shown.
    func listing(of path: String) async throws -> [ProviderEntry] {
        let entries = try await nas.entries(of: path)
        await workingSet.observe(folder: path, entries: entries)
        return entries
    }

    /// Downloads the file at `path` into the domain's temporary folder, reporting to `progress`, and returns where it is.
    func fetch(_ path: String, progress: Progress) async throws -> (url: URL, entry: ProviderEntry) {
        let entry = try await self.entry(at: path)
        guard entry.kind == .file else { throw NSFileProviderError(.noSuchItem) }
        let downloaded = try await nas.download(path: path, named: entry.name, delegate: DownloadProgress(progress))
        defer { try? FileManager.default.removeItem(at: downloaded.deletingLastPathComponent()) }
        let folder = try manager?.temporaryDirectoryURL() ?? URL.temporaryDirectory
        let destination = folder.appending(path: UUID().uuidString, directoryHint: .notDirectory)
        try FileManager.default.moveItem(at: downloaded, to: destination)
        return (destination, entry)
    }

    // MARK: Writing

    /// Makes a file or folder `name` in the folder `parent`. A taken name is `filenameCollision`, unless the system says the
    /// item may already be there and it is the same.
    func create(name: String, in parent: String, folder: Bool, contents: URL?, mayAlreadyExist: Bool) async throws -> ProviderEntry {
        guard parent != FileLink.home, let path = ProviderIdentity.child(name, in: parent) else { throw NSFileProviderError(.cannotSynchronize) }
        let size = try contents.map { try Int64($0.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0) } ?? 0
        if let taken = try await existing(path) {
            guard mayAlreadyExist, taken.kind == (folder ? .folder : .file), folder || taken.size == size else { throw NSFileProviderError(.filenameCollision) }
            return taken
        }
        var landed = path
        if folder {
            try await nas.makeFolder(path)
        } else {
            guard size <= Self.uploadLimit else { throw ServiceError(status: 413, type: "payload_too_large", message: "Nas takes files up to 200 MiB") }
            landed = try await upload(contents, size: size, named: name, to: parent).path
        }
        let made = try await entry(at: landed)
        await workingSet.applied(removed: [], added: [made])
        return made
    }

    private func upload(_ contents: URL?, size: Int64, named name: String, to parent: String) async throws -> NasUploaded {
        let mediaType = UTType(filenameExtension: (name as NSString).pathExtension)?.preferredMIMEType ?? "application/octet-stream"
        if let contents { return try await nas.upload(contents, named: name, mediaType: mediaType, to: parent) }
        let empty = URL.temporaryDirectory.appending(path: "empty-\(UUID().uuidString)", directoryHint: .notDirectory)
        FileManager.default.createFile(atPath: empty.path(percentEncoded: false), contents: nil)
        defer { try? FileManager.default.removeItem(at: empty) }
        return try await nas.upload(empty, named: name, mediaType: mediaType, to: parent)
    }

    /// Replaces the file's contents when `contents` is given, then renames or moves it to `name` in `parent`. A file changed on
    /// the box since `base` is a conflict, `cannotSynchronize`. The result's identifier is the new path when it moved.
    func modify(_ path: String, name: String, in parent: String, contents: URL?, base: Data?) async throws -> ProviderEntry {
        let current = try await entry(at: path)
        let target = ProviderIdentity.child(name, in: parent)
        let moving = target != nil && target != path
        guard !moving || (ProviderIdentity.parent(of: path) != FileLink.home && parent != FileLink.home && !ProviderIdentity.isInside(parent, folder: path)) else { throw NSFileProviderError(.cannotSynchronize) }
        if let contents {
            guard current.kind == .file, base.map({ ProviderIdentity.contentIsCurrent($0, entry: current) }) ?? true else { throw NSFileProviderError(.cannotSynchronize) }
            let size = try Int64(contents.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0)
            guard size <= Self.replaceLimit else { throw NSFileProviderError(.cannotSynchronize) }
            do {
                // The write names the version just checked, so a change in the moment between is refused, not overwritten.
                try await nas.write(Data(contentsOf: contents, options: .mappedIfSafe), to: path, ifMatch: current.etag)
            } catch let error as ServiceError where error.type == "file_conflict" {
                throw NSFileProviderError(.cannotSynchronize)
            }
        }
        var landed = path
        if moving, let target {
            try await nas.move(path, to: target)
            landed = target
        }
        let made = try await entry(at: landed)
        await workingSet.applied(removed: landed == path ? [] : [path], added: [made])
        return made
    }

    /// Moves the item at `path` into the box's trash, as the app's files do; nothing is deleted for good. An item already gone
    /// is the outcome asked for. A file changed since `base` is kept, `cannotSynchronize`.
    func delete(_ path: String, base: Data?) async throws {
        guard ProviderIdentity.parent(of: path) != FileLink.home else { throw NSFileProviderError(.cannotSynchronize) }
        guard let current = try await existing(path) else {
            Self.log.notice("code=files_delete_already_gone")
            return
        }
        guard current.kind == .folder || base.map({ ProviderIdentity.contentIsCurrent($0, entry: current) }) ?? true else { throw NSFileProviderError(.cannotSynchronize) }
        try await nas.trash(path)
        await workingSet.applied(removed: [path], added: [])
    }

    // MARK: Watching

    /// Reads the box for changes every `pollInterval` and whenever Nas signals one (terminals and tasks, which is how an agent's
    /// work shows; its own file writes publish nothing), and tells the system's working set when something differs.
    func startWatching() {
        let stream = ReconnectingStream<Void>(name: "Nas files") { try await self.nas.changes() }
        let signalled = Task { @MainActor in
            await stream.run(connected: { await self.check() }, received: { _ in await self.check() })
        }
        let polled = Task {
            while !Task.isCancelled {
                do { try await Task.sleep(for: Self.pollInterval) } catch { return }
                await self.check()
            }
        }
        watching.withLock { $0 = [signalled, polled] }
    }

    /// Stops watching.
    func stopWatching() {
        watching.withLock { tasks in
            tasks.forEach { $0.cancel() }
            tasks = []
        }
    }

    private func check() async {
        do {
            if try await workingSet.hasChanges() { await signalWorkingSet() }
            lastFailure.withLock { $0 = nil }
        } catch is CancellationError {
            return
        } catch {
            let code = ProviderFailure.outcome(for: error).log
            guard lastFailure.withLock({ let changed = $0 != code; $0 = code; return changed }) else { return }
            Self.log.error("code=\(code, privacy: .public) op=watch \(error.localizedDescription, privacy: .public)")
        }
    }

    private func signalWorkingSet() async {
        guard let manager else { return }
        do {
            try await manager.signalEnumerator(for: .workingSet)
        } catch {
            Self.log.error("code=files_signal_failed \(error.localizedDescription, privacy: .public)")
        }
    }
}

/// Feeds a download's progress to the progress the system shows.
final class DownloadProgress: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    private let parent: Progress

    init(_ parent: Progress) {
        self.parent = parent
    }

    func urlSession(_ session: URLSession, didCreateTask task: URLSessionTask) {
        parent.addChild(task.progress, withPendingUnitCount: parent.totalUnitCount)
    }
}
