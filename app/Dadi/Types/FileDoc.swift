import Foundation

/// FileDoc is one text file open for editing, as it stands against the box: thaali's document model (its `doc.ts`), so
/// the two clients treat a file the same way. The words being edited live in the editor; `dirty` says they differ from
/// `base`. A change on the box never replaces unsaved edits: it becomes `pending`, or, after a refused save,
/// `conflict`, and the person chooses.
struct FileDoc: Equatable, Sendable {
    /// The file as the box held it when it was last read or written here.
    struct Version: Equatable, Sendable, Codable {
        var text: String
        /// Nas's validator for exactly these bytes, sent back as `if_match`.
        var etag: String
    }

    /// Who changed the file under the editor, and when.
    struct Change: Equatable, Sendable {
        /// Nas's `by`: `user`, `helper:<task>`, or `unknown` when the change was only seen by reading.
        var by: String
        var at: Date

        /// Who `by` names, in words.
        var who: String { by == "user" ? "you" : by.hasPrefix("helper:") ? "a helper" : "something on the box" }
    }

    /// A save the box refused because the file is no longer the one that was read: the box's version, held for the choice.
    struct Conflict: Equatable, Sendable {
        var theirs: Version
        var change: Change
    }

    /// What moves a document.
    enum Event: Sendable {
        /// The editor's words now differ, or no longer differ, from `base`.
        case edited(dirty: Bool)
        /// The box says the file is now `etag`.
        case changed(etag: String, Change)
        /// A change on the box was read in, nothing being unsaved.
        case followed(Version, Change)
        case saving
        case saved(Version)
        /// The save was refused; this is what the box holds.
        case refused(theirs: Version, Change)
        /// The save did not reach the box.
        case failed
        /// The box's version was taken in place of the edits.
        case reloaded(Version)
        /// The edits are kept over the box's version, which becomes the base the next save names.
        case kept
    }

    var base: Version
    var dirty = false
    var saving = false
    /// The box changed the file while edits were unsaved.
    var pending: Change?
    var conflict: Conflict?
    /// The version the last followed change replaced, and that change: what "what changed" compares with.
    var followedFrom: Version?
    var followedBy: Change?

    /// A document just read from the box.
    init(_ base: Version) { self.base = base }

    /// Whether a save may go out now.
    var saves: Bool { dirty && !saving && conflict == nil && pending == nil }

    /// Takes `event`.
    mutating func step(_ event: Event) {
        switch event {
        case .edited(let dirty):
            self.dirty = dirty
        case .changed(let etag, let change):
            if etag != base.etag, !saving, dirty { pending = change }
        case .followed(let version, let change):
            let before = base
            self = FileDoc(version)
            (followedFrom, followedBy) = (before, change)
        case .saving:
            saving = true
        case .saved(let version):
            (base, dirty, saving, pending, conflict) = (version, false, false, nil, nil)
        case .refused(let theirs, let change):
            saving = false
            conflict = Conflict(theirs: theirs, change: change)
        case .failed:
            saving = false
        case .reloaded(let version):
            let (from, by) = (followedFrom, followedBy)
            self = FileDoc(version)
            (followedFrom, followedBy) = (from, by)
        case .kept:
            guard let conflict else { return }
            base = conflict.theirs
            (self.conflict, pending) = (nil, nil)
        }
    }
}
