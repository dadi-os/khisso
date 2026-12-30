import Foundation

/// A link to a file or folder on the box, as messages carry them: `file://` followed by the absolute path, each segment
/// percent-encoded and a trailing slash on a folder, the same as thaali writes and reads.
struct FileLink: Hashable, Identifiable {
    /// The owner's home on the box (`/var/home/ankur`, Nas's `DADI_OWNER_HOME`): the root of the box's files and of every link.
    static let home = "/var/home/ankur"

    static let scheme = "file://"

    /// Absolute, with no trailing slash except for the root.
    let path: String
    /// True when the link points at a folder.
    let folder: Bool
    /// The lines of the file the link points at (`#L40` or `#L40-L52`, as thaali writes them); nil for the whole file.
    var lines: ClosedRange<Int>?

    var id: String { path }

    /// The last segment of `path`.
    var name: String { Self.baseName(path) }

    /// The link target: `file://` and the encoded path.
    var href: String {
        let encoded = path.split(separator: "/", omittingEmptySubsequences: false).map { Self.encode(String($0)) }.joined(separator: "/")
        let anchor = lines.map { $0.lowerBound == $0.upperBound ? "#L\($0.lowerBound)" : "#L\($0.lowerBound)-L\($0.upperBound)" } ?? ""
        return Self.scheme + encoded + (folder && !encoded.hasSuffix("/") ? "/" : "") + anchor
    }

    /// The Markdown a message carries: the name as the text, brackets escaped, and `href` as the target.
    var markdown: String {
        "[\(name.replacing("\\", with: "\\\\").replacing("[", with: "\\[").replacing("]", with: "\\]"))](\(href))"
    }

    init(path: String, folder: Bool) {
        self.path = path
        self.folder = folder
    }

    /// Reads a link target as `href` writes it; nil for anything that is not an absolute `file://` path or that climbs with `.` or `..`.
    init?(href: String) {
        let parts = href.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)
        guard href.hasPrefix(Self.scheme + "/"), let decoded = String(parts[0].dropFirst(Self.scheme.count)).removingPercentEncoding else { return nil }
        let segments = decoded.split(separator: "/", omittingEmptySubsequences: false).enumerated().filter { $0.offset == 0 || !$0.element.isEmpty }.map(\.element)
        guard !segments.contains(where: { $0 == ".." || $0 == "." }) else { return nil }
        let joined = segments.joined(separator: "/")
        self.init(path: joined.isEmpty ? "/" : joined, folder: decoded.hasSuffix("/"))
        if parts.count > 1, !folder { lines = Self.lines(String(parts[1])) }
    }

    /// The lines an anchor names: `L40` is line 40, `L40-L52` lines 40 to 52; nil for anything else.
    static func lines(_ anchor: String) -> ClosedRange<Int>? {
        let ends = anchor.split(separator: "-").map { $0.hasPrefix("L") ? Int($0.dropFirst()) : nil }
        guard (1...2).contains(ends.count), let from = ends[0], from > 0, let to = ends.last ?? from, to >= from else { return nil }
        return from...to
    }

    /// `text` with a line per link ahead of it, the way a message opens with its files, so the links draw as the
    /// message's link lines.
    static func prepending(_ links: [FileLink], to text: String) -> String {
        guard !links.isEmpty else { return text }
        let block = links.map(\.markdown).joined(separator: "\n")
        return text.isEmpty ? block + "\n" : block + "\n" + text
    }

    /// The folders from the box home (or the root, for a path outside it) down to `path` itself, outermost first.
    static func trail(of path: String) -> [FileLink] {
        let inHome = path == home || path.hasPrefix(home + "/")
        var at = inHome ? home : ""
        let rest = path.dropFirst(at.count).split(separator: "/").map(String.init)
        return [FileLink(path: at.isEmpty ? "/" : at, folder: true)] + rest.map { name in
            at += "/" + name
            return FileLink(path: at, folder: true)
        }
    }

    /// The last segment of an absolute path.
    static func baseName(_ path: String) -> String {
        path.split(separator: "/").last.map(String.init) ?? path
    }

    /// What `encodeURIComponent` leaves alone, without the parentheses, which would end a Markdown link early.
    private static let unreserved = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.!~*'")

    private static func encode(_ segment: String) -> String {
        segment.addingPercentEncoding(withAllowedCharacters: unreserved) ?? segment
    }

    /// The folder uploads land in for the month `now` falls in, in `calendar`'s time: `<home>/Inbox/<yyyy-mm>`.
    static func inboxFolder(_ now: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month], from: now)
        return home + "/Inbox/" + String(format: "%04d-%02d", parts.year!, parts.month!)
    }

    private static let line = try! NSRegularExpression(pattern: #"^\[(?:\\.|[^\]\\])*\]\((file:///[^)\s]*)\)$"#)

    /// The links a message opens with, one Markdown link to a file per line as the composer writes them, and the rest of
    /// the message after them.
    static func leading(in content: String) -> (links: [FileLink], rest: String) {
        var links: [FileLink] = []
        var lines = content.split(separator: "\n", omittingEmptySubsequences: false)[...]
        while let first = lines.first {
            let text = String(first)
            guard let match = line.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
                  let target = Range(match.range(at: 1), in: text),
                  let link = FileLink(href: String(text[target]))
            else { break }
            links.append(link)
            lines = lines.dropFirst()
        }
        return (links, lines.joined(separator: "\n"))
    }
}
