import Foundation

/// A file or folder of the box as the Files provider keeps it: what an item's identity, versions and changes are derived from.
/// Symlinks never become one, as Nas reports them as themselves and the provider cannot show where they point.
struct ProviderEntry: Codable, Hashable, Sendable {
    /// What the entry is.
    enum Kind: String, Codable, Sendable {
        case file, folder
    }

    /// Absolute on the box, as in a `file://` link; the item's identity.
    let path: String
    let kind: Kind
    let size: Int64
    /// Last modification, in milliseconds since 1970: the precision the versions keep.
    let modified: Int64
    /// Nas's validator of a file's bytes, which a replacement names so nothing newer is written over; nil for a folder
    /// and for an entry kept by a build that did not know it.
    var etag: String?

    /// The last segment of `path`; the home itself is named dadi.
    var name: String { path == FileLink.home ? "dadi" : FileLink.baseName(path) }

    /// The box home, the root every domain starts from.
    static let home = ProviderEntry(path: FileLink.home, kind: .folder, size: 0, modified: 0)

    init(path: String, kind: Kind, size: Int64, modified: Int64, etag: String? = nil) {
        self.etag = etag
        self.path = path
        self.kind = kind
        self.size = size
        self.modified = modified
    }

    /// The entry Nas listed, or nil for a symlink.
    init?(_ entry: NasFileEntry) {
        switch entry.kind {
        case .file: self.init(path: entry.path, kind: .file, size: entry.size, modified: Int64(entry.modified.timeIntervalSince1970 * 1000), etag: entry.etag)
        case .folder: self.init(path: entry.path, kind: .folder, size: 0, modified: Int64(entry.modified.timeIntervalSince1970 * 1000))
        case .symlink: return nil
        }
    }
}

/// What changed in the folders the provider tracks: entries added or changed, and paths that are gone.
struct ProviderChanges: Codable, Equatable, Sendable {
    var updated: [ProviderEntry] = []
    var deleted: [String] = []

    /// Nothing changed.
    var isEmpty: Bool { updated.isEmpty && deleted.isEmpty }

    /// What differs between a folder's `old` and `new` entries: new and changed entries, and the paths no longer listed. A
    /// rename shows as the old path deleted and the new one added, because a path is the identity.
    static func between(_ old: [ProviderEntry], _ new: [ProviderEntry]) -> ProviderChanges {
        let before = Dictionary(old.map { ($0.path, $0) }, uniquingKeysWith: { _, last in last })
        let after = Set(new.map(\.path))
        return ProviderChanges(
            updated: new.filter { before[$0.path] != $0 },
            deleted: old.map(\.path).filter { !after.contains($0) }
        )
    }

    /// Adds `later`, which supersedes: an entry updated after a delete is no longer deleted, and the reverse.
    mutating func absorb(_ later: ProviderChanges) {
        for path in later.deleted {
            updated.removeAll { $0.path == path }
            if !deleted.contains(path) { deleted.append(path) }
        }
        for entry in later.updated {
            deleted.removeAll { $0 == entry.path }
            updated.removeAll { $0.path == entry.path }
            updated.append(entry)
        }
    }
}
