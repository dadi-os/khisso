import FileProvider
import Foundation

/// How the Files provider names things: an item's identifier is its absolute box path (the home is the root container), and
/// its versions are derived from the size and modification time Nas reports, since Nas has no file id and no etag. A rename
/// or a move therefore changes an item's identifier.
enum ProviderIdentity {
    /// The identifier of the entry at `path`.
    static func identifier(for path: String) -> NSFileProviderItemIdentifier {
        path == FileLink.home ? .rootContainer : NSFileProviderItemIdentifier(rawValue: path)
    }

    /// The box path `identifier` stands for; nil for the working set, the trash container and anything outside the home.
    static func path(of identifier: NSFileProviderItemIdentifier) -> String? {
        if identifier == .rootContainer { return FileLink.home }
        let raw = identifier.rawValue
        guard raw.hasPrefix(FileLink.home + "/"), !raw.hasSuffix("/"), !raw.split(separator: "/").contains(where: { $0 == ".." || $0 == "." }) else { return nil }
        return raw
    }

    /// The folder `path` is in; the home is its own parent.
    static func parent(of path: String) -> String {
        guard path != FileLink.home, let slash = path.lastIndex(of: "/") else { return FileLink.home }
        let parent = String(path[..<slash])
        return parent.hasPrefix(FileLink.home) ? parent : FileLink.home
    }

    /// The path of `name` in `folder`; nil when `name` is not one plain file name.
    static func child(_ name: String, in folder: String) -> String? {
        guard !name.isEmpty, name != ".", name != "..", !name.contains("/") else { return nil }
        return folder + "/" + name
    }

    /// Whether `path` is `folder` or inside it.
    static func isInside(_ path: String, folder: String) -> Bool {
        path == folder || path.hasPrefix(folder + "/")
    }

    /// The version of an entry's bytes: its size and modification time.
    static func contentVersion(of entry: ProviderEntry) -> Data {
        Data("\(entry.size):\(entry.modified)".utf8)
    }

    /// The version of an entry's attributes: its name and modification time.
    static func metadataVersion(of entry: ProviderEntry) -> Data {
        Data("\(entry.name):\(entry.modified)".utf8)
    }

    /// Whether the content version a client based its change on is still the entry's. A client that has none yet (the item
    /// was made on the phone and never synced) conflicts with nothing.
    static func contentIsCurrent(_ base: Data, entry: ProviderEntry) -> Bool {
        base == NSFileProviderItemVersion.beforeFirstSyncComponent || base == contentVersion(of: entry)
    }
}
