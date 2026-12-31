import Foundation
import os

/// What an editor asks of the box: a file's text with the etag that names it, its etag alone, and a save that names the
/// version it was edited from. A path that is gone answers Nas's 404 from `read` and `etag`.
struct FileSaving: Sendable {
    /// The file's text and the etag of exactly those bytes.
    var read: @Sendable (_ path: String) async throws -> FileDoc.Version
    /// The file's etag now.
    var etag: @Sendable (_ path: String) async throws -> String?
    /// Saves `text` over the version `ifMatch` names and answers the new etag; throws `file_conflict` when the file moved on.
    /// With nil it writes whatever is there, which an editor asks only for a file that is gone.
    var write: @Sendable (_ text: String, _ path: String, _ ifMatch: String?) async throws -> String
}

/// FileEditor is one text file being edited on the phone, saved as thaali saves it: by itself once typing has been quiet
/// for a moment, on leaving and when the app goes to the background, never by asking. Every save names the version the
/// edits were made from, so the box refuses it when the file has moved on and nothing is ever written over; then both
/// versions are held and the person takes theirs or keeps his own. Words the box has not taken (it could not be reached,
/// or the app ended first) wait in ``FileDrafts`` and go out, still naming their version, when the box is back. A change
/// made on the box while nothing is unsaved is read in as it happens. A file that is moved, renamed or trashed on the box
/// under unsaved words is `gone`: the words stay, and are written there again as a new file only when asked.
@MainActor
@Observable
final class FileEditor {
    /// How long typing must be quiet before a save, as on thaali.
    static let pause: Duration = .milliseconds(800)

    let path: String
    private(set) var doc: FileDoc
    /// The words in the editor now.
    private(set) var text: String
    /// Counts each time the words were replaced from outside the editor (a followed change, Take theirs), which is when
    /// the text view takes them in.
    private(set) var replaced = 0
    /// Why the last save did not reach the box; nil once it has, or when none is owed.
    private(set) var failure: String?
    /// Whether the file is no longer on the box: it was moved, renamed or trashed there.
    private(set) var gone = false
    /// Counts the changes read in from the box while nothing was unsaved; `doc.followedBy` says who made the last.
    private(set) var followed = 0

    @ObservationIgnored private let box: FileSaving
    @ObservationIgnored private let drafts: FileDrafts
    @ObservationIgnored private let pause: Duration
    @ObservationIgnored private var waiting: Task<Void, Never>?
    @ObservationIgnored private var following = false
    /// The last change the box announced for this file, which names who a refused save lost to.
    @ObservationIgnored private var heard: FileDoc.Change?
    private let log = Logger(subsystem: "Khisso", category: "FileEditor")

    /// - Parameters:
    ///   - version: the file as the box holds it, or, with `draft`, as it was when the draft was made.
    ///   - draft: words kept from before that the box has not taken; they open as unsaved edits and are sent at once.
    init(path: String, version: FileDoc.Version, draft: String? = nil, box: FileSaving, drafts: FileDrafts, pause: Duration = FileEditor.pause) {
        (self.path, self.box, self.drafts, self.pause) = (path, box, drafts, pause)
        doc = FileDoc(version)
        text = draft ?? version.text
        if let draft, draft != version.text {
            doc.step(.edited(dirty: true))
            schedule(after: .zero)
        }
    }

    /// The editor's words changed.
    func edited(_ text: String) {
        guard text != self.text else { return }
        self.text = text
        doc.step(.edited(dirty: text != doc.base.text))
        if doc.dirty { schedule(after: pause) } else { drafts.drop(path) }
    }

    /// Saves now if a save is owed: on leaving the file, on the app going to the background, and for Try again.
    func flush() async {
        waiting?.cancel()
        await save()
    }

    /// The box may hold a newer version: an event named this file, or the stream reopened. Unsaved edits are never
    /// replaced; a clean file takes the new version in. A save that failed for want of the box is sent again.
    func boxChanged(_ change: FileDoc.Change?) async {
        if let change, change.by != "user" {
            heard = change
            if doc.conflict?.change.by == "unknown" { doc.conflict?.change = change }
        }
        if failure != nil, doc.saves, !gone { await save() }
        guard !doc.saving, !following, doc.conflict == nil else { return }
        let etag: String
        do {
            guard let now = try await box.etag(path) else { return }
            etag = now
        } catch where Self.isGone(error) {
            gone = true
            return
        } catch {
            return
        }
        // It is there. A file that was gone and is back as it was takes the words it is owed; back as something else,
        // it is one more change.
        let back = gone
        gone = false
        guard etag != doc.base.etag else {
            if back, doc.saves { schedule(after: .zero) }
            return
        }
        let change = change ?? FileDoc.Change(by: "unknown", at: .now)
        guard !doc.dirty else { return doc.step(.changed(etag: etag, change)) }
        following = true
        defer { following = false }
        guard let next = try? await box.read(path), !doc.dirty else { return }
        text = next.text
        replaced += 1
        followed += 1
        doc.step(.followed(next, change))
    }

    /// Reads the box's version of a file that changed under unsaved edits, to choose between the two.
    func review() async {
        guard let pending = doc.pending else { return }
        await refuse(pending)
    }

    /// Gives up the edits for the box's version.
    func takeTheirs() {
        guard let theirs = doc.conflict?.theirs else { return }
        waiting?.cancel()
        text = theirs.text
        replaced += 1
        doc.step(.reloaded(theirs))
        drafts.drop(path)
        failure = nil
    }

    /// Keeps the edits: they are saved over the version that was just shown, by its name.
    func keepMine() async {
        doc.step(.kept)
        await flush()
    }

    /// Writes the words of a file that is gone as a new file where it was. Nothing is written over: when something is
    /// there again it is read, and the choice between the two is shown instead.
    func saveAsNew() async {
        guard gone, !doc.saving else { return }
        waiting?.cancel()
        let sent = text
        do {
            if try await exists() {
                gone = false
                return await refuse(heard ?? FileDoc.Change(by: "unknown", at: .now))
            }
            doc.step(.saving)
            let etag = try await box.write(sent, path, nil)
            gone = false
            landed(sent, etag: etag)
        } catch {
            doc.step(.failed)
            failure = Self.words(error)
        }
    }

    /// Whether `error` is the box saying nothing is at the path.
    private static func isGone(_ error: Error) -> Bool { (error as? ServiceError)?.status == 404 }

    /// Why a save failed, in words: the box out of reach, else what it answered.
    private static func words(_ error: Error) -> String { error is URLError ? "Can’t reach the box" : error.localizedDescription }

    private func exists() async throws -> Bool {
        do {
            _ = try await box.etag(path)
            return true
        } catch where Self.isGone(error) {
            return false
        }
    }

    private func schedule(after wait: Duration) {
        waiting?.cancel()
        waiting = Task { [weak self] in
            try? await Task.sleep(for: wait)
            guard !Task.isCancelled else { return }
            await self?.save()
        }
    }

    private func save() async {
        // Unsaved words are on the phone before anything is sent, and while a choice or a gone file holds the save back.
        if doc.dirty { drafts.keep(.init(path: path, text: text, base: doc.base)) }
        guard doc.saves, !gone else { return }
        let sent = text
        doc.step(.saving)
        do {
            landed(sent, etag: try await box.write(sent, path, doc.base.etag))
        } catch let error as ServiceError where error.type == "file_conflict" {
            await refuse(doc.pending ?? heard ?? FileDoc.Change(by: "unknown", at: .now))
        } catch {
            doc.step(.failed)
            failure = Self.words(error)
            log.warning("save of \(self.path, privacy: .private) failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// The box holds `sent` as `etag`. Words typed while it travelled are owed in turn.
    private func landed(_ sent: String, etag: String) {
        failure = nil
        doc.step(.saved(.init(text: sent, etag: etag)))
        if text == sent {
            drafts.drop(path)
        } else {
            doc.step(.edited(dirty: true))
            drafts.keep(.init(path: path, text: text, base: doc.base))
            schedule(after: pause)
        }
    }

    /// Holds the box's version beside the edits. Words that turn out the same are no conflict; a file that is no longer
    /// there is gone.
    private func refuse(_ change: FileDoc.Change) async {
        do {
            let theirs = try await box.read(path)
            failure = nil
            if theirs.text == text {
                doc.step(.saved(theirs))
                drafts.drop(path)
            } else {
                doc.step(.refused(theirs: theirs, change))
            }
        } catch where Self.isGone(error) {
            doc.step(.failed)
            (gone, failure) = (true, nil)
        } catch {
            doc.step(.failed)
            failure = Self.words(error)
        }
    }
}
