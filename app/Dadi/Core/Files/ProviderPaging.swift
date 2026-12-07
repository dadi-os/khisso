import FileProvider
import Foundation

/// Splits a folder's entries into the pages the system asks for. Nas lists a folder whole, so the enumerator holds the listing
/// and a page names where in it to carry on.
enum ProviderPaging {
    /// Entries per page.
    static let size = 200

    private static let prefix = "dadi-page:"

    /// The entries of the page at `page`, and the page after it; nil when this was the last. A page the system made (the
    /// initial ones) starts at the first entry.
    static func slice(_ entries: [ProviderEntry], at page: NSFileProviderPage, size: Int = ProviderPaging.size) -> (entries: [ProviderEntry], next: NSFileProviderPage?) {
        let start = min(offset(of: page), entries.count)
        let end = min(start + size, entries.count)
        return (Array(entries[start..<end]), end < entries.count ? NSFileProviderPage(Data("\(prefix)\(end)".utf8)) : nil)
    }

    /// Whether `page` is where a listing starts.
    static func isFirst(_ page: NSFileProviderPage) -> Bool { offset(of: page) == 0 }

    private static func offset(of page: NSFileProviderPage) -> Int {
        let text = String(decoding: page.rawValue, as: UTF8.self)
        guard text.hasPrefix(prefix), let offset = Int(text.dropFirst(prefix.count)), offset >= 0 else { return 0 }
        return offset
    }
}
