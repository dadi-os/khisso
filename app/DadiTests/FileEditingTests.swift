import Foundation
import Testing
@testable import Khisso

/// A scripted box for one file: what it holds, whether it answers, and a helper that writes to it or takes it away.
private actor OneFile {
    var text: String
    var version = 1
    var reachable = true
    var removed = false
    private(set) var writes: [(text: String, ifMatch: String?)] = []

    init(_ text: String) { self.text = text }

    var etag: String { "v\(version)" }

    func helperWrites(_ text: String) {
        self.text = text
        version += 1
    }

    func cut(_ off: Bool) { reachable = !off }

    /// A helper moves the file away, or puts it back as it was.
    func helperRemoves(_ away: Bool = true) { removed = away }

    func read() throws -> FileDoc.Version {
        guard reachable else { throw URLError(.cannotConnectToHost) }
        guard !removed else { throw ServiceError(status: 404, type: "not_found", message: "not_found") }
        return .init(text: text, etag: etag)
    }

    func write(_ text: String, ifMatch: String?) throws -> String {
        guard reachable else { throw URLError(.cannotConnectToHost) }
        if let ifMatch {
            guard !removed, ifMatch == etag else { throw ServiceError(status: 409, type: "file_conflict", message: "the file changed") }
        }
        writes.append((text, ifMatch))
        (self.text, removed) = (text, false)
        version += 1
        return etag
    }

    nonisolated var saving: FileSaving {
        FileSaving(read: { _ in try await self.read() }, etag: { _ in try await self.read().etag }, write: { text, _, ifMatch in try await self.write(text, ifMatch: ifMatch) })
    }
}

/// A text file edited on the phone: saved by itself, never over something newer, and never lost.
@MainActor
struct FileEditorTests {
    private let path = "\(FileLink.home)/Documents/notes.md"

    private func opened(_ file: OneFile, drafts: FileDrafts = FileDrafts(folder: nil)) async throws -> FileEditor {
        FileEditor(path: path, version: try await file.read(), box: file.saving, drafts: drafts, pause: .milliseconds(20))
    }

    private func until(_ done: () -> Bool) async {
        for _ in 0..<200 where !done() { try? await Task.sleep(for: .milliseconds(10)) }
    }

    @Test func typingIsSavedAfterAPauseNamingTheVersionItCameFrom() async throws {
        let file = OneFile("one\n")
        let editor = try await opened(file)
        editor.edited("one\ntw")
        editor.edited("one\ntwo\n")
        #expect(editor.doc.dirty)
        await until { !editor.doc.dirty }
        let writes = await file.writes
        #expect(writes.count == 1 && writes[0].text == "one\ntwo\n" && writes[0].ifMatch == "v1", "one save once the typing went quiet, naming what was read")
        #expect(editor.doc.base == .init(text: "one\ntwo\n", etag: "v2") && editor.failure == nil)
        editor.edited("one\n")
        editor.edited("one\ntwo\n")
        try? await Task.sleep(for: .milliseconds(80))
        #expect(await file.writes.count == 1, "words typed back to what is saved owe no save")
    }

    @Test func aSaveOverANewerVersionIsRefusedAndBothAreHeld() async throws {
        let file = OneFile("one\n")
        let drafts = FileDrafts(folder: nil)
        let editor = try await opened(file, drafts: drafts)
        await file.helperWrites("one\nhelper\n")
        editor.edited("one\nmine\n")
        await until { editor.doc.conflict != nil }
        #expect(editor.doc.conflict?.theirs == .init(text: "one\nhelper\n", etag: "v2"))
        let afterRefusal = await file.text
        #expect(afterRefusal == "one\nhelper\n" && editor.text == "one\nmine\n", "nothing was written over, and nothing of his is lost")
        #expect(drafts.draft(of: path)?.text == "one\nmine\n")
        editor.edited("one\nmine again\n")
        try? await Task.sleep(for: .milliseconds(80))
        #expect(await file.writes.isEmpty, "no save goes out while the choice is open")
        #expect(drafts.draft(of: path) == .init(path: path, text: "one\nmine again\n", base: .init(text: "one\n", etag: "v1")), "words typed while it is open are kept on the phone too")
        await editor.keepMine()
        let afterKeeping = await file.text
        #expect(afterKeeping == "one\nmine again\n" && editor.doc.conflict == nil && !editor.doc.dirty)
        #expect(await file.writes.last?.ifMatch == "v2", "keeping mine names the version that was shown")
        #expect(drafts.draft(of: path) == nil)
    }

    @Test func takingTheirsGivesUpTheEdits() async throws {
        let file = OneFile("one\n")
        let editor = try await opened(file)
        await file.helperWrites("theirs\n")
        editor.edited("mine\n")
        await until { editor.doc.conflict != nil }
        let before = editor.replaced
        editor.takeTheirs()
        #expect(editor.text == "theirs\n" && editor.replaced == before + 1 && !editor.doc.dirty && editor.doc.base.etag == "v2")
        try? await Task.sleep(for: .milliseconds(80))
        #expect(await file.writes.isEmpty)
    }

    @Test func aChangeOnTheBoxIsFollowedOnlyWhenNothingIsUnsaved() async throws {
        let file = OneFile("one\n")
        let editor = try await opened(file)
        await file.helperWrites("one\nhelper\n")
        await editor.boxChanged(.init(by: "helper:t1", at: .now))
        #expect(editor.text == "one\nhelper\n" && editor.replaced == 1 && editor.doc.followedBy?.who == "a helper" && editor.doc.followedFrom?.text == "one\n")
        await editor.boxChanged(.init(by: "user", at: .now))
        #expect(editor.replaced == 1, "the box naming the version held is not a change")

        let slow = FileEditor(path: path, version: try await file.read(), box: file.saving, drafts: FileDrafts(folder: nil), pause: .seconds(60))
        slow.edited("mine\n")
        await file.helperWrites("helper again\n")
        await slow.boxChanged(.init(by: "helper:t1", at: .now))
        #expect(slow.text == "mine\n" && slow.doc.pending?.who == "a helper", "unsaved words stay as they are")
        await slow.review()
        #expect(slow.doc.conflict?.theirs.text == "helper again\n")
    }

    @Test func wordsTheBoxCouldNotTakeWaitAndGoOutWhenItIsBack() async throws {
        let file = OneFile("one\n")
        let folder = FileManager.default.temporaryDirectory.appending(path: "drafts-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let editor = try await opened(file, drafts: FileDrafts(folder: folder))
        await file.cut(true)
        editor.edited("one\noffline\n")
        await until { editor.failure != nil }
        #expect(editor.failure == "Can’t reach the box" && editor.doc.dirty)

        // The app ends. A new run finds the words on disk, with the version they were made from.
        let kept = FileDrafts(folder: folder)
        #expect(kept.draft(of: path) == .init(path: path, text: "one\noffline\n", base: .init(text: "one\n", etag: "v1")))
        await file.cut(false)
        let again = FileEditor(path: path, version: try #require(kept.draft(of: path)).base, draft: kept.draft(of: path)?.text, box: file.saving, drafts: kept, pause: .milliseconds(20))
        await until { !again.doc.dirty }
        let afterRelaunch = await file.text
        #expect(afterRelaunch == "one\noffline\n" && kept.draft(of: path) == nil && FileDrafts(folder: folder).all.isEmpty)
        #expect(await file.writes.last?.ifMatch == "v1")

        // The same editor, still open when the box comes back, sends by itself.
        await file.cut(true)
        again.edited("one\noffline\nmore\n")
        await until { again.failure != nil }
        await file.cut(false)
        await again.boxChanged(nil)
        let afterReturn = await file.text
        #expect(afterReturn == "one\noffline\nmore\n" && again.failure == nil && !again.doc.dirty)
    }

    @Test func aFileRemovedUnderUnsavedWordsKeepsThemAndIsWrittenAgainOnlyWhenAsked() async throws {
        let file = OneFile("one\n")
        let drafts = FileDrafts(folder: nil)
        let editor = try await opened(file, drafts: drafts)
        await file.helperRemoves()
        editor.edited("one\nmine\n")
        await until { editor.gone }
        #expect(editor.gone && editor.doc.dirty && editor.failure == nil && editor.doc.conflict == nil)
        #expect(drafts.draft(of: path)?.text == "one\nmine\n")
        editor.edited("one\nmine and more\n")
        try? await Task.sleep(for: .milliseconds(80))
        #expect(await file.writes.isEmpty, "nothing is written where the file was until it is asked for")
        await editor.saveAsNew()
        let onBox = await file.text
        #expect(onBox == "one\nmine and more\n" && !editor.gone && !editor.doc.dirty && drafts.draft(of: path) == nil)
        #expect(await file.writes.last?.ifMatch == nil)

        // Something is there again by the time it is asked: nothing is written over it, and the choice is shown.
        await file.helperRemoves()
        editor.edited("mine\n")
        await until { editor.gone }
        await file.helperRemoves(false)
        await file.helperWrites("theirs\n")
        await editor.saveAsNew()
        #expect(!editor.gone && editor.doc.conflict?.theirs.text == "theirs\n" && editor.text == "mine\n")
        #expect(await file.text == "theirs\n")
    }

    @Test func aFileRemovedWithNothingUnsavedIsGoneAndOneThatReturnsIsFollowed() async throws {
        let file = OneFile("one\n")
        let editor = try await opened(file)
        await file.helperRemoves()
        await editor.boxChanged(.init(by: "helper:t1", at: .now))
        #expect(editor.gone && !editor.doc.dirty)
        await file.helperRemoves(false)
        await editor.boxChanged(nil)
        #expect(!editor.gone && editor.text == "one\n" && editor.followed == 0, "back as it was is no change")
        await file.helperWrites("two\n")
        await editor.boxChanged(.init(by: "helper:t1", at: .now))
        #expect(editor.text == "two\n" && editor.followed == 1)
    }

    @Test func aDraftOfAFileThatMovedOnOpensAsAConflict() async throws {
        let file = OneFile("one\n")
        let old = try await file.read()
        await file.helperWrites("one\nhelper\n")
        let editor = FileEditor(path: path, version: old, draft: "one\nmine\n", box: file.saving, drafts: FileDrafts(folder: nil), pause: .milliseconds(20))
        await until { editor.doc.conflict != nil }
        #expect(editor.doc.conflict?.theirs.text == "one\nhelper\n" && editor.text == "one\nmine\n")
        #expect(await file.text == "one\nhelper\n")
    }
}

/// What changed between two texts, by line.
struct FileDiffTests {
    @Test func changedLinesStandWithALittleAroundThemAndTheRestFolds() {
        let old = (1...12).map { "line \($0)" }.joined(separator: "\n") + "\n"
        let new = old.replacingOccurrences(of: "line 6\n", with: "line six\nand more\n")
        #expect(FileDiff.rows(old: old, new: new) == [
            .gap(3), .same("line 4"), .same("line 5"), .gone("line 6"), .added("line six"), .added("and more"), .same("line 7"), .same("line 8"), .gap(4),
        ])
        #expect(FileDiff.rows(old: old, new: old).isEmpty)
        #expect(FileDiff.rows(old: "", new: "a\n") == [.added("a")])
        #expect(FileDiff.rows(old: "a\nb\n", new: "a\n") == [.same("a"), .gone("b")])
    }
}

/// The home's changes against the stubbed box (``FileBox``), which keeps what is written and refuses as Nas does.
@MainActor @Suite(.serialized) struct FileChangesTests {
    private let documents = "\(FileLink.home)/Documents"

    private func files(drafts: URL? = nil) -> (FilesStore, UndoManager) {
        FileBox.reset()
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        let manager = UndoManager()
        let store = FilesStore(nas: Services(transport: Transport(session: URLSession(configuration: config))).nas, undo: UndoLedger(manager: { manager }), drafts: drafts)
        return (store, manager)
    }

    private func names(_ store: FilesStore) async throws -> [String] { try await store.list(documents).entries.map(\.name) }

    private func until(_ done: () async -> Bool) async {
        for _ in 0..<200 { if await done() { return }; try? await Task.sleep(for: .milliseconds(10)) }
    }

    @Test func aNewFileAndFolderAreListedAndATakenNameIsRefused() async throws {
        let (store, _) = files()
        let file = try await store.newFile(named: " new-notes.md ", in: documents)
        #expect(file.path == "\(documents)/new-notes.md" && !file.folder)
        #expect(store.takeFresh(file.path) && !store.takeFresh(file.path), "a file just made opens for editing, once")
        _ = try await store.newFolder(named: "New trips", in: documents)
        let listed = try await names(store)
        #expect(listed.prefix(2) == ["New trips", "Receipts"] && listed.contains("new-notes.md"))
        await #expect(throws: FilesStore.NameFault.taken("notes.txt")) { _ = try await store.newFile(named: "notes.txt", in: documents) }
        await #expect(throws: FilesStore.NameFault.taken("new-notes.md")) { _ = try await store.newFolder(named: "new-notes.md", in: documents) }
        await #expect(throws: FilesStore.NameFault.empty) { _ = try await store.newFile(named: "  ", in: documents) }
        await #expect(throws: FilesStore.NameFault.slash) { _ = try await store.newFile(named: "a/b", in: documents) }
    }

    @Test func aRenameAMoveAndTheTrashAreEachTakenBackByUndo() async throws {
        let (store, manager) = files()
        let notes = FileLink(path: "\(documents)/notes.txt", folder: false)
        let renamed = try await store.rename(notes, to: "renamed.txt")
        var listed = try await names(store)
        #expect(listed.contains("renamed.txt") && !listed.contains("notes.txt"))
        await #expect(throws: FilesStore.NameFault.taken("budget.csv")) { _ = try await store.rename(renamed, to: "budget.csv") }
        #expect(manager.undoActionName == "Rename")
        manager.undo()
        await until { (try? await self.names(store).contains("notes.txt")) == true }
        listed = try await names(store)
        #expect(listed.contains("notes.txt") && !listed.contains("renamed.txt"))

        let trips = try await store.newFolder(named: "New trips", in: documents)
        let moved = try await store.move(notes, into: trips.path)
        listed = try await names(store)
        #expect(moved.path == "\(trips.path)/notes.txt" && !listed.contains("notes.txt"))
        #expect(try await store.list(trips.path).entries.map(\.name) == ["notes.txt"])
        await #expect(throws: FilesStore.NameFault.taken("notes.txt")) { _ = try await store.move(FileLink(path: "\(documents)/Receipts/notes.txt", folder: false), into: trips.path) }
        manager.undo()
        await until { (try? await self.names(store).contains("notes.txt")) == true }

        try await store.trash(notes)
        listed = try await names(store)
        #expect(!listed.contains("notes.txt") && manager.undoActionName == "Move to Trash")
        manager.undo()
        await until { (try? await self.names(store).contains("notes.txt")) == true }
        listed = try await names(store)
        #expect(listed.contains("notes.txt"), "a shake puts it back where it was")
    }

    @Test func aTextFileIsReadWithItsEtagAndSavedOnlyOverThatVersion() async throws {
        let (store, _) = files()
        let path = "\(documents)/notes.txt"
        let read = try await store.readVersion(path)
        let etag = try await store.stat(path).etag
        #expect(!read.text.isEmpty && read.etag == etag)
        let editor = try await store.editor(of: path)
        let same = try await store.editor(of: path)
        #expect(same === editor, "one editor for a file")
        editor.edited(read.text + "more\n")
        await editor.flush()
        let saved = try await store.readVersion(path).text
        #expect(saved == read.text + "more\n" && !editor.doc.dirty && !store.hasDraft(path))

        let handoff = try await store.editor(of: "\(documents)/handoff.md")
        handoff.edited("mine\n")
        await handoff.flush()
        #expect(handoff.doc.conflict?.theirs.text.contains("From the helper") == true, "the helper's write landed first, so the save was refused")
        let held = try await store.readVersion("\(documents)/handoff.md").text
        #expect(held.contains("From the helper"))

        // The words the box refused go with the file when it is renamed, still naming the version they were made from.
        #expect(store.hasDraft("\(documents)/handoff.md"))
        let renamed = try await store.rename(FileLink(path: "\(documents)/handoff.md", folder: false), to: "renamed-handoff.md")
        #expect(store.hasDraft(renamed.path) && !store.hasDraft("\(documents)/handoff.md"))
    }

    @Test func aPageHearsOnlyTheChangesThatAreItsOwn() async throws {
        let (store, _) = files()
        let seen = store.changeCount
        #expect(!store.changed(since: seen, at: documents, folder: true))
        let following = Task { await store.follow() }
        defer { following.cancel() }
        // The stream opening is the box being back: every page reads again.
        await until { store.changeCount > seen }
        #expect(store.changed(since: seen, at: documents, folder: true) && store.changed(since: seen, at: "\(documents)/budget.csv", folder: false))
        let opened = store.changeCount
        // A move announces both ends back to back; each folder hears of its own end whichever came last.
        let trips = try await store.newFolder(named: "New trips", in: documents)
        _ = try await store.move(FileLink(path: "\(documents)/Receipts/notes.txt", folder: false), into: trips.path)
        await until { store.changed(since: opened, at: trips.path, folder: true) && store.changed(since: opened, at: "\(documents)/Receipts", folder: true) }
        #expect(store.changed(since: opened, at: trips.path, folder: true))
        #expect(store.changed(since: opened, at: "\(documents)/Receipts", folder: true))
        #expect(store.changed(since: opened, at: "\(documents)/Receipts/notes.txt", folder: false))
        #expect(!store.changed(since: opened, at: "\(documents)/budget.csv", folder: false) && !store.changed(since: opened, at: "\(FileLink.home)/Photos", folder: true))
        #expect(!store.changed(since: store.changeCount, at: trips.path, folder: true))
    }

    @Test func wordsKeptForAFileThatIsGoneAreSavedAsANewFileOrGivenUp() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "drafts-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let lost = "\(documents)/new-lost.md", taken = "\(documents)/notes.txt", dropped = "\(documents)/new-dropped.md"
        let kept = FileDrafts(folder: folder)
        for path in [lost, taken, dropped] { kept.keep(.init(path: path, text: "mine\n", base: .init(text: "", etag: "1-0"))) }
        let (store, _) = files(drafts: folder)
        try await store.saveDraftAsNew(lost)
        let saved = try await store.readVersion(lost).text
        #expect(saved == "mine\n" && !store.hasDraft(lost))
        // Something is at the path: nothing is written over it and the words stay kept.
        let before = try await store.readVersion(taken).text
        try await store.saveDraftAsNew(taken)
        let after = try await store.readVersion(taken).text
        #expect(after == before && store.hasDraft(taken))
        store.discardDraft(dropped)
        #expect(!store.hasDraft(dropped) && FileDrafts(folder: folder).all.map(\.path) == [taken])
    }
}
