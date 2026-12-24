import FileProvider
import Foundation
import Testing
@testable import Khisso

/// The Files provider's logic: identity and versions from paths, paging, the comparison that finds changes, the working set
/// and its anchors, and how Nas failures reach the system. The extension itself needs the system and is checked on a device.
@Suite struct FilesProviderTests {
    private let home = FileLink.home

    private func file(_ path: String, size: Int64 = 10, modified: Int64 = 1_000) -> ProviderEntry {
        ProviderEntry(path: path, kind: .file, size: size, modified: modified)
    }

    private func folder(_ path: String) -> ProviderEntry {
        ProviderEntry(path: path, kind: .folder, size: 0, modified: 1_000)
    }

    /// Lists folders from a table that a test changes between reads, and fails the ones it marks.
    private final class Box: FolderListing, @unchecked Sendable {
        private let lock = NSLock()
        private var folders: [String: [ProviderEntry]]
        private var failures: [String: Error] = [:]

        init(_ folders: [String: [ProviderEntry]]) { self.folders = folders }

        func set(_ path: String, _ entries: [ProviderEntry]?) { lock.withLock { folders[path] = entries } }
        func fail(_ path: String, with error: Error?) { lock.withLock { failures[path] = error } }

        func entries(of path: String) async throws -> [ProviderEntry] {
            try lock.withLock {
                if let error = failures[path] { throw error }
                guard let entries = folders[path] else { throw ServiceError(status: 404, type: "not_found", message: "gone") }
                return entries
            }
        }
    }

    // MARK: Identity and versions

    @Test func theHomeIsTheRootAndEverythingElseIsItsPath() {
        #expect(ProviderIdentity.identifier(for: home) == .rootContainer)
        #expect(ProviderIdentity.identifier(for: home + "/Projects/a.md").rawValue == home + "/Projects/a.md")
        #expect(ProviderIdentity.path(of: .rootContainer) == home)
        #expect(ProviderIdentity.path(of: NSFileProviderItemIdentifier(rawValue: home + "/Projects/a.md")) == home + "/Projects/a.md")
    }

    @Test func identifiersOutsideTheHomeHaveNoPath() {
        #expect(ProviderIdentity.path(of: .workingSet) == nil)
        #expect(ProviderIdentity.path(of: .trashContainer) == nil)
        #expect(ProviderIdentity.path(of: NSFileProviderItemIdentifier(rawValue: "/etc/passwd")) == nil)
        #expect(ProviderIdentity.path(of: NSFileProviderItemIdentifier(rawValue: home + "/../etc")) == nil)
        #expect(ProviderIdentity.path(of: NSFileProviderItemIdentifier(rawValue: home + "/Projects/")) == nil)
    }

    @Test func parentsAndChildrenFollowThePath() {
        #expect(ProviderIdentity.parent(of: home + "/Projects/a.md") == home + "/Projects")
        #expect(ProviderIdentity.parent(of: home + "/Projects") == home)
        #expect(ProviderIdentity.parent(of: home) == home)
        #expect(ProviderIdentity.child("a.md", in: home + "/Projects") == home + "/Projects/a.md")
        #expect(ProviderIdentity.child("a/b", in: home) == nil)
        #expect(ProviderIdentity.child("..", in: home) == nil)
        #expect(ProviderIdentity.child("", in: home) == nil)
        #expect(ProviderIdentity.isInside(home + "/A/b", folder: home + "/A"))
        #expect(!ProviderIdentity.isInside(home + "/AB", folder: home + "/A"))
    }

    @Test func contentVersionFollowsSizeAndTimeAndMetadataVersionTheName() {
        let a = file(home + "/Documents/a.md", size: 5, modified: 100)
        #expect(ProviderIdentity.contentVersion(of: a) != ProviderIdentity.contentVersion(of: file(a.path, size: 6, modified: 100)))
        #expect(ProviderIdentity.contentVersion(of: a) != ProviderIdentity.contentVersion(of: file(a.path, size: 5, modified: 101)))
        #expect(ProviderIdentity.contentVersion(of: a) == ProviderIdentity.contentVersion(of: file(a.path, size: 5, modified: 100)))
        #expect(ProviderIdentity.metadataVersion(of: a) != ProviderIdentity.metadataVersion(of: file(home + "/Documents/b.md", size: 5, modified: 100)))
    }

    @Test func aChangeBasedOnAnOldVersionConflictsButOneBeforeTheFirstSyncDoesNot() {
        let current = file(home + "/Documents/a.md", size: 5, modified: 100)
        #expect(ProviderIdentity.contentIsCurrent(ProviderIdentity.contentVersion(of: current), entry: current))
        #expect(!ProviderIdentity.contentIsCurrent(ProviderIdentity.contentVersion(of: file(current.path, size: 4, modified: 90)), entry: current))
        #expect(ProviderIdentity.contentIsCurrent(NSFileProviderItemVersion.beforeFirstSyncComponent, entry: current))
    }

    @Test func entriesComeFromNasWithoutSymlinks() throws {
        func nas(_ kind: String, size: Int) throws -> NasFileEntry {
            try ServiceJSON.decoder.decode(NasFileEntry.self, from: Data(#"{"name":"x","path":"\#(home)/x","kind":"\#(kind)","size":\#(size),"modified":"2026-12-01T10:00:00.250Z","media_type":""}"#.utf8))
        }
        let made = try #require(ProviderEntry(try nas("file", size: 42)))
        #expect(made.kind == .file && made.size == 42 && made.modified == 1_796_119_200_250 && made.name == "x")
        #expect(ProviderEntry(try nas("folder", size: 4096))?.size == 0)
        #expect(ProviderEntry(try nas("symlink", size: 3)) == nil)
    }

    // MARK: Paging

    @Test func aFolderIsListedInPagesFromTheInitialOne() {
        let entries = (0..<5).map { file(home + "/Photos/\($0).jpg") }
        let first = ProviderPaging.slice(entries, at: .initialByName, size: 2)
        #expect(first.entries == Array(entries[0..<2]))
        let second = ProviderPaging.slice(entries, at: first.next!, size: 2)
        #expect(second.entries == Array(entries[2..<4]))
        let last = ProviderPaging.slice(entries, at: second.next!, size: 2)
        #expect(last.entries == [entries[4]] && last.next == nil)
        #expect(ProviderPaging.isFirst(.initialByDate) && !ProviderPaging.isFirst(first.next!))
    }

    @Test func aFolderThatFitsOnePageHasNoNextPage() {
        let entries = [file(home + "/Photos/a.jpg")]
        let page = ProviderPaging.slice(entries, at: .initialByName)
        #expect(page.entries == entries && page.next == nil)
        #expect(ProviderPaging.slice([], at: .initialByName).entries.isEmpty)
    }

    // MARK: Comparing listings

    @Test func addedChangedAndRemovedEntriesAreTold() {
        let old = [file(home + "/Documents/a"), file(home + "/Documents/b"), file(home + "/Documents/c")]
        let new = [file(home + "/Documents/a"), file(home + "/Documents/b", size: 99), file(home + "/Documents/d")]
        let changes = ProviderChanges.between(old, new)
        #expect(Set(changes.updated.map(\.path)) == [home + "/Documents/b", home + "/Documents/d"])
        #expect(changes.deleted == [home + "/Documents/c"])
        #expect(ProviderChanges.between(old, old).isEmpty)
    }

    @Test func aRenameIsADeleteAndAnAdd() {
        let changes = ProviderChanges.between([file(home + "/Documents/old.md")], [file(home + "/Documents/new.md")])
        #expect(changes.deleted == [home + "/Documents/old.md"])
        #expect(changes.updated.map(\.path) == [home + "/Documents/new.md"])
    }

    @Test func aLaterChangeSupersedesAnEarlierOne() {
        var changes = ProviderChanges(updated: [file(home + "/a")], deleted: [home + "/b"])
        changes.absorb(ProviderChanges(updated: [file(home + "/b")], deleted: [home + "/a"]))
        #expect(changes.updated.map(\.path) == [home + "/b"] && changes.deleted == [home + "/a"])
    }

    // MARK: Working set

    @Test func nothingChangedKeepsTheAnchor() async throws {
        let box = Box([home: [folder(home + "/Documents")]])
        let set = ProviderWorkingSet(source: box, file: nil)
        await set.observe(folder: home, entries: try await box.entries(of: home))
        let anchor = await set.anchor
        let found = try await set.changes(since: anchor)
        #expect(found.changes.isEmpty && found.anchor == anchor)
        #expect(try await !set.hasChanges())
    }

    @Test func changesAreHandedOutOnceAndMoveTheAnchor() async throws {
        let box = Box([home + "/Documents": [file(home + "/Documents/a"), file(home + "/Documents/b")]])
        let set = ProviderWorkingSet(source: box, file: nil)
        await set.observe(folder: home + "/Documents", entries: try await box.entries(of: home + "/Documents"))
        let before = await set.anchor
        box.set(home + "/Documents", [file(home + "/Documents/a", size: 11), file(home + "/Documents/c")])
        #expect(try await set.hasChanges())
        let found = try await set.changes(since: before)
        #expect(Set(found.changes.updated.map(\.path)) == [home + "/Documents/a", home + "/Documents/c"])
        #expect(found.changes.deleted == [home + "/Documents/b"])
        #expect(found.anchor != before)
        let again = try await set.changes(since: found.anchor)
        #expect(again.changes.isEmpty && again.anchor == found.anchor)
    }

    @Test func anAnchorThatIsNotCurrentExpires() async throws {
        let set = ProviderWorkingSet(source: Box([:]), file: nil)
        await #expect(throws: ProviderWorkingSet.AnchorExpired.self) { try await set.changes(since: Data("elsewhere:1".utf8)) }
    }

    @Test func aFolderThatWentTakesItsTrackedFoldersWithIt() async throws {
        let box = Box([home + "/Projects": [folder(home + "/Projects/x")], home + "/Projects/x": [file(home + "/Projects/x/a")], home + "/Projects/x/y": [file(home + "/Projects/x/y/b")]])
        let set = ProviderWorkingSet(source: box, file: nil)
        for path in [home + "/Projects", home + "/Projects/x", home + "/Projects/x/y"] { await set.observe(folder: path, entries: try await box.entries(of: path)) }
        box.set(home + "/Projects", [])
        box.set(home + "/Projects/x", nil)
        box.set(home + "/Projects/x/y", nil)
        let found = try await set.changes(since: await set.anchor)
        #expect(Set(found.changes.deleted) == [home + "/Projects/x", home + "/Projects/x/a", home + "/Projects/x/y/b"])
        #expect(await set.entries.isEmpty)
    }

    @Test func aFailedListingFailsTheCheckAndChangesNothing() async throws {
        let box = Box([home: [file(home + "/a")]])
        let set = ProviderWorkingSet(source: box, file: nil)
        await set.observe(folder: home, entries: try await box.entries(of: home))
        box.fail(home, with: URLError(.cannotConnectToHost))
        let before = await set.anchor
        await #expect(throws: URLError.self) { try await set.changes(since: before) }
        #expect(await set.anchor == before)
        box.fail(home, with: nil)
        #expect(try await !set.hasChanges())
    }

    @Test func aListingThatDisagreesWithWhatTheSystemKnewIsKeptForTheNextChanges() async throws {
        let set = ProviderWorkingSet(source: Box([home + "/Documents": [file(home + "/Documents/a")]]), file: nil)
        await set.observe(folder: home + "/Documents", entries: [file(home + "/Documents/a"), file(home + "/Documents/b")])
        await set.observe(folder: home + "/Documents", entries: [file(home + "/Documents/a")])
        let found = try await set.changes(since: await set.anchor)
        #expect(found.changes.deleted == [home + "/Documents/b"])
    }

    @Test func theProvidersOwnWritesDoNotComeBackAsChanges() async throws {
        let box = Box([home + "/Documents": [file(home + "/Documents/a")]])
        let set = ProviderWorkingSet(source: box, file: nil)
        await set.observe(folder: home + "/Documents", entries: try await box.entries(of: home + "/Documents"))
        let made = file(home + "/Documents/new.md", size: 3)
        box.set(home + "/Documents", [file(home + "/Documents/a"), made])
        await set.applied(removed: [], added: [made])
        #expect(try await !set.hasChanges())
    }

    @Test func aFolderTheProviderMovedReportsItsOldContentsDeleted() async throws {
        let box = Box([home + "/Projects": [folder(home + "/Projects/x")], home + "/Projects/x": [file(home + "/Projects/x/a")]])
        let set = ProviderWorkingSet(source: box, file: nil)
        for path in [home + "/Projects", home + "/Projects/x"] { await set.observe(folder: path, entries: try await box.entries(of: path)) }
        box.set(home + "/Projects", [folder(home + "/Projects/z")])
        box.set(home + "/Projects/x", nil)
        await set.applied(removed: [home + "/Projects/x"], added: [folder(home + "/Projects/z")])
        let found = try await set.changes(since: await set.anchor)
        #expect(Set(found.changes.deleted) == [home + "/Projects/x", home + "/Projects/x/a"])
    }

    @Test func theTrackedFoldersAreBoundedAndKeptBetweenRuns() async throws {
        let state = URL.temporaryDirectory.appending(path: "files-state-\(UUID().uuidString).json", directoryHint: .notDirectory)
        defer { try? FileManager.default.removeItem(at: state) }
        let box = Box([:])
        let set = ProviderWorkingSet(source: box, file: state)
        for index in 0..<(ProviderWorkingSet.folderLimit + 3) { await set.observe(folder: home + "/F\(index)", entries: [file(home + "/F\(index)/a")]) }
        #expect(await set.entries.count == ProviderWorkingSet.folderLimit)
        #expect(!(await set.entries.contains { $0.path == home + "/F0/a" }))
        let reopened = ProviderWorkingSet(source: box, file: state)
        #expect(await reopened.anchor == set.anchor)
        #expect(await reopened.entries == set.entries)
    }

    // MARK: Errors

    @Test func nasFailuresBecomeTheErrorThatMakesTheSystemActRight() {
        func code(_ status: Int, _ type: String) -> NSFileProviderError.Code { ProviderFailure.outcome(for: ServiceError(status: status, type: type, message: "")).code }
        #expect(code(404, "not_found") == .noSuchItem)
        #expect(code(409, "conflict") == .filenameCollision)
        #expect(code(403, "forbidden") == .cannotSynchronize)
        #expect(code(413, "payload_too_large") == .cannotSynchronize)
        #expect(code(400, "invalid_request") == .cannotSynchronize)
        #expect(code(502, "unexpected_response") == .serverUnreachable)
    }

    @Test func aBoxThatCannotBeReachedIsUnreachableAndACancelIsACancel() {
        for failure in [URLError.Code.notConnectedToInternet, .cannotConnectToHost, .cannotFindHost, .timedOut, .networkConnectionLost] {
            #expect(ProviderFailure.outcome(for: URLError(failure)).code == .serverUnreachable)
        }
        #expect((ProviderFailure.error(for: CancellationError()) as? CocoaError)?.code == .userCancelled)
        #expect((ProviderFailure.error(for: URLError(.cancelled)) as? CocoaError)?.code == .userCancelled)
        #expect(ProviderFailure.outcome(for: NSFileProviderError(.noSuchItem)).code == .noSuchItem)
        #expect(ProviderFailure.outcome(for: URLError(.badServerResponse)).code == .cannotSynchronize)
    }

    @Test func aFolderIsGoneWhenNasSaysSoOrItIsNoFolder() {
        #expect(ProviderFailure.isGone(ServiceError(status: 404, type: "not_found", message: "")))
        #expect(ProviderFailure.isGone(ServiceError(status: 400, type: "invalid_request", message: "")))
        #expect(!ProviderFailure.isGone(ServiceError(status: 403, type: "forbidden", message: "")))
        #expect(!ProviderFailure.isGone(URLError(.timedOut)))
    }
}

private extension NSFileProviderPage {
    /// The pages the system itself starts a listing with.
    static var initialByName: NSFileProviderPage { NSFileProviderPage(NSFileProviderPage.initialPageSortedByName as Data) }
    static var initialByDate: NSFileProviderPage { NSFileProviderPage(NSFileProviderPage.initialPageSortedByDate as Data) }
}
