import Foundation
import os

/// The files in the dadi home, through Nas: what a link points at, its contents, the uploads that put a file into the
/// month's Inbox, the text files open for editing with the drafts the box has not taken, and the changes to the home
/// itself (a new file or folder, a rename, a move, the trash), each of which a shake takes back.
@MainActor
@Observable
final class FilesStore {
    /// A name that cannot be used.
    enum NameFault: LocalizedError, Equatable {
        case empty, slash, taken(String)

        var errorDescription: String? {
            switch self {
            case .empty: "A name is needed."
            case .slash: "A name cannot hold a slash."
            case .taken(let name): "“\(name)” is already here."
            }
        }
    }

    /// How many changes of the home have been heard: a page reads it to learn of one, then asks `changed(since:at:folder:)`
    /// whether what it shows was among them.
    private(set) var changeCount = 0
    /// The last changes heard, each with the count it made; a nil path is everything (the stream reopened, an undo ran).
    @ObservationIgnored private var heardPaths: [(count: Int, path: String?)] = []
    /// How many changes are remembered; a page that has fallen further behind reads again whatever they were.
    private static let heardKept = 64
    /// Files made here that no page has shown yet.
    @ObservationIgnored private var fresh: Set<String> = []

    @ObservationIgnored private let nas: NasClient
    @ObservationIgnored private let undo: UndoLedger?
    @ObservationIgnored private let drafts: FileDrafts
    @ObservationIgnored private var editors: [String: WeakEditor] = [:]
    private let log = Logger(subsystem: "Khisso", category: "FilesStore")

    private struct WeakEditor { weak var editor: FileEditor? }

    /// Where unsaved words are kept between runs.
    static var draftsFolder: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?.appending(path: "file-drafts")
    }

    /// - Parameters:
    ///   - undo: the app's undo ledger; nil records nothing.
    ///   - drafts: where unsaved words are kept between runs; nil keeps them in memory (tests, the harness).
    init(nas: NasClient, undo: UndoLedger? = nil, drafts: URL? = nil) {
        (self.nas, self.undo) = (nas, undo)
        self.drafts = FileDrafts(folder: drafts)
    }

    /// The entry at `path`.
    func stat(_ path: String) async throws -> NasFileEntry { try await nas.stat(path) }

    /// Downloads the file at `path` to a local URL in a temporary folder of its own, with no notice when it fails: for a
    /// picture inside a document, whose place says so itself.
    func fetch(_ path: String) async throws -> URL { try await nas.download(path: path, named: FileLink.baseName(path)) }

    /// The files and folders whose names match `query`, those under `near` first.
    func find(_ query: String, near: String) async throws -> NasFound { try await nas.find(query, near: near) }

    /// The entries of the folder at `path`.
    func list(_ path: String) async throws -> NasFileList { try await nas.list(path) }

    /// Downloads a file to a local URL.
    func download(_ entry: NasFileEntry) async throws -> URL { try await LocalNotice.watching("files.open", "Couldn’t open \(entry.name)") { try await nas.download(entry) } }

    /// Uploads the staged `files` to the month's Inbox and returns their box paths; `report` hears each file's state.
    func uploadToInbox(_ files: [DraftFile], report: (UUID, UploadState) -> Void) async throws -> [String] {
        try await LocalNotice.watching("files.upload", "Not sent: a file didn’t upload") {
            try await Inbox.upload(files, now: .now, put: { folder, file in
                try await self.nas.upload(file.url, named: file.name, mediaType: file.mediaType, to: folder)
            }, report: report)
        }
    }

    // MARK: Editing

    /// A text file and the etag that names exactly those bytes. Nas answers an etag only from a stat, so the file is read
    /// between two stats and stands only when both agree: one more try, then the read fails.
    func readVersion(_ path: String) async throws -> FileDoc.Version {
        for _ in 0..<2 {
            let before = try await nas.stat(path)
            let url = try await nas.download(path: path, named: FileLink.baseName(path))
            defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
            let text = try String(contentsOf: url, encoding: .utf8)
            let after = try await nas.stat(path)
            if let etag = after.etag, etag == before.etag { return .init(text: text, etag: etag) }
        }
        throw ServiceError(status: 409, type: "file_moved", message: "\(FileLink.baseName(path)) kept changing while it was read.")
    }

    /// Whether words of `path` wait to be saved.
    func hasDraft(_ path: String) -> Bool { drafts.draft(of: path) != nil }

    /// The editor of the file at `path`: the one already open, or a new one over the box's version, or over a draft the
    /// box never took, whose words open as unsaved edits of the version they were made from.
    func editor(of path: String) async throws -> FileEditor {
        if let open = editors[path]?.editor { return open }
        let saving = FileSaving(
            read: { [weak self] path in
                guard let self else { throw CancellationError() }
                return try await self.readVersion(path)
            },
            etag: { [nas] path in try await nas.stat(path).etag },
            write: { [nas] text, path, ifMatch in try await nas.write(text: text, to: path, ifMatch: ifMatch) }
        )
        let made: FileEditor
        if let draft = drafts.draft(of: path) {
            made = FileEditor(path: path, version: draft.base, draft: draft.text, box: saving, drafts: drafts)
        } else {
            made = FileEditor(path: path, version: try await readVersion(path), box: saving, drafts: drafts)
        }
        editors[path] = WeakEditor(editor: made)
        return made
    }

    /// Follows the box's file changes until cancelled. Each time the stream opens, the box is back: drafts it never took
    /// are sent, and every open editor looks at its file again, since events are not replayed.
    func follow() async {
        await ReconnectingStream(name: "Nas", open: nas.fileChanges).run(
            connected: { [weak self] in await self?.boxIsBack() },
            received: { [weak self] change in await self?.heard(change) }
        )
    }

    /// Whether a change heard after the count `seen` touches the page of `path`: the path itself, or, for a folder's
    /// listing, something directly in it.
    func changed(since seen: Int, at path: String, folder: Bool) -> Bool {
        guard let oldest = heardPaths.first?.count, oldest <= seen + 1 else { return changeCount > seen }
        return heardPaths.contains { one in
            guard one.count > seen, let touched = one.path else { return one.count > seen }
            return touched == path || (folder && FileLink.trail(of: touched).dropLast().last?.path == path)
        }
    }

    /// Whether `path` was just made here and no page has shown it yet, which is when it opens for editing at once.
    /// Asking takes the mark.
    func takeFresh(_ path: String) -> Bool { fresh.remove(path) != nil }

    /// Counts one change of `path`, or of everything for nil.
    private func note(_ path: String?) {
        changeCount += 1
        heardPaths.append((changeCount, path))
        if heardPaths.count > Self.heardKept { heardPaths.removeFirst(heardPaths.count - Self.heardKept) }
    }

    private func heard(_ change: NasFileChange) async {
        note(change.path)
        await editors[change.path]?.editor?.boxChanged(.init(by: change.by, at: change.at))
    }

    private func boxIsBack() async {
        editors = editors.filter { $0.value.editor != nil }
        for held in editors.values { await held.editor?.boxChanged(nil) }
        for draft in drafts.all where editors[draft.path]?.editor == nil {
            do {
                _ = try await nas.write(text: draft.text, to: draft.path, ifMatch: draft.base.etag)
                drafts.drop(draft.path)
            } catch let error as ServiceError where error.type == "file_conflict" {
                // The file moved on, or is gone, while the words waited. They stay, and opening the file shows the choice.
                if (try? await readVersion(draft.path))?.text == draft.text { drafts.drop(draft.path) }
            } catch {
                log.warning("draft not sent: \(error.localizedDescription, privacy: .public)")
            }
        }
        note(nil)
    }

    /// Writes the unsaved words kept for `path`, whose file is gone, as a new file there. Nothing is written over: when
    /// something is at the path again the words stay kept, and opening it shows the choice between the two.
    func saveDraftAsNew(_ path: String) async throws {
        guard let draft = drafts.draft(of: path) else { return }
        try await LocalNotice.watching("files.draft", "Couldn’t save \(FileLink.baseName(path))") {
            do {
                _ = try await nas.stat(path)
            } catch let error as ServiceError where error.status == 404 {
                _ = try await nas.write(text: draft.text, to: path, ifMatch: nil)
                drafts.drop(path)
            }
        }
        note(path)
    }

    /// Gives up the unsaved words kept for `path`.
    func discardDraft(_ path: String) {
        drafts.drop(path)
        note(path)
    }

    // MARK: Changes to the home

    /// Makes an empty file named `name` in `folder` and answers its link. A taken name is refused, never replaced.
    func newFile(named name: String, in folder: String) async throws -> FileLink {
        let path = try await free(name, in: folder)
        return try await LocalNotice.watching("files.new", "Couldn’t make \(name)", unless: { $0 is NameFault }) {
            _ = try await nas.write(text: "", to: path, ifMatch: nil)
            fresh.insert(path)
            record(path, name: "New File", undo: { [nas] in try await nas.trash(path) }, redo: { [nas] in _ = try await nas.write(text: "", to: path, ifMatch: nil) })
            return FileLink(path: path, folder: false)
        }
    }

    /// Makes a folder named `name` in `folder` and answers its link.
    func newFolder(named name: String, in folder: String) async throws -> FileLink {
        let path = try await free(name, in: folder)
        return try await LocalNotice.watching("files.new", "Couldn’t make \(name)", unless: { $0 is NameFault }) {
            try await nas.makeFolder(path)
            record(path, name: "New Folder", undo: { [nas] in try await nas.trash(path) }, redo: { [nas] in try await nas.makeFolder(path) })
            return FileLink(path: path, folder: true)
        }
    }

    /// Renames `link` in its folder and answers where it now is.
    func rename(_ link: FileLink, to name: String) async throws -> FileLink {
        let folder = FileLink.trail(of: link.path).dropLast().last?.path ?? FileLink.home
        return try await relocate(link, to: try await free(name, in: folder), as: "Rename")
    }

    /// Moves `link` into `folder` under its own name and answers where it now is.
    func move(_ link: FileLink, into folder: String) async throws -> FileLink {
        try await relocate(link, to: try await free(link.name, in: folder), as: "Move")
    }

    /// Moves `link` to the box's trash. A shake puts it back where it was.
    func trash(_ link: FileLink) async throws {
        try await LocalNotice.watching("files.trash", "Couldn’t move \(link.name) to the trash") {
            let lies = TrashPlace(try await nas.trash(link.path))
            record(link.path, name: "Move to Trash", undo: { [nas] in try await nas.move(lies.path, to: link.path) }, redo: { [nas] in lies.path = try await nas.trash(link.path) })
        }
    }

    private func relocate(_ link: FileLink, to path: String, as name: String) async throws -> FileLink {
        try await LocalNotice.watching("files.move", "Couldn’t \(name.lowercased()) \(link.name)", unless: { $0 is NameFault }) {
            try await carry(link.path, to: path)
            record(path, name: name, undo: { [weak self] in try await self?.carry(path, to: link.path) }, redo: { [weak self] in try await self?.carry(link.path, to: path) })
            return FileLink(path: path, folder: link.folder)
        }
    }

    /// Moves `from` to `to` on the box, and with it the unsaved words kept for it or for anything under it.
    private func carry(_ from: String, to: String) async throws {
        try await nas.move(from, to: to)
        drafts.moved(from: from, to: to)
    }

    /// The path of `name` in `folder`, once the name is usable and nothing there has it.
    private func free(_ name: String, in folder: String) async throws -> String {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw NameFault.empty }
        guard !name.contains("/") else { throw NameFault.slash }
        let path = "\(folder)/\(name)"
        do {
            _ = try await nas.stat(path)
        } catch let error as ServiceError where error.status == 404 {
            return path
        }
        throw NameFault.taken(name)
    }

    /// Records a change to the home for the shake; each side says its own failure and tells the pages to read again.
    private func record(_ key: String, name: String, undo back: @escaping @MainActor () async throws -> Void, redo again: @escaping @MainActor () async throws -> Void) {
        func run(_ action: @escaping @MainActor () async throws -> Void) -> @MainActor () -> Void {
            { [weak self] in
                Task { @MainActor in
                    _ = try? await LocalNotice.watching("files.undo", "Couldn’t undo \(name.lowercased())") { try await action() }
                    self?.note(nil)
                }
            }
        }
        undo?.record(key: "file:\(key)", name: name, undo: run(back), redo: run(again))
    }
}

/// Where a trashed thing lies now, which each trip to the trash answers anew.
@MainActor
private final class TrashPlace {
    var path: String
    init(_ path: String) { self.path = path }
}
