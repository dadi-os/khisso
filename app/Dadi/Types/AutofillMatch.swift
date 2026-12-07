import Foundation

/// How a vault login is matched to what AutoFill asks for: a site a field belongs to, named as a bare domain or a URL. The
/// same rule fills the identity store the app keeps and orders the extension's list.
enum AutofillMatch {
    /// The lowercase host a service identifier names: "Example.com", "https://login.example.com/path" and
    /// "login.example.com:8443" give "example.com", "login.example.com" and "login.example.com". Nil when it names none.
    static func host(of identifier: String) -> String? {
        let text = identifier.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, let host = URL(string: text.contains("://") ? text : "https://\(text)")?.host(percentEncoded: false), !host.isEmpty else { return nil }
        return host.lowercased()
    }

    /// How closely two hosts name one site: the same host, or one a subdomain of the other (which must itself have a dot, so
    /// "com" is nobody's parent); nil when they are unrelated.
    enum Closeness: Int, Comparable {
        case same
        case related

        static func < (lhs: Closeness, rhs: Closeness) -> Bool { lhs.rawValue < rhs.rawValue }

        /// How `itemHost` stands to `target`; nil when unrelated.
        init?(itemHost: String, target: String) {
            if itemHost == target {
                self = .same
            } else if (target.contains(".") && itemHost.hasSuffix("." + target)) || (itemHost.contains(".") && target.hasSuffix("." + itemHost)) {
                self = .related
            } else {
                return nil
            }
        }
    }

    /// The hosts of every website a login lists.
    static func hosts(of item: ChaaviItem) -> [String] {
        (item.login?.uris ?? []).compactMap { host(of: $0.uri) }
    }

    /// How well `item` fits `targets` (most specific first): the first target any of its sites matches, then how closely;
    /// nil when none does.
    static func fit(of item: ChaaviItem, to targets: [String]) -> (target: Int, closeness: Closeness)? {
        let hosts = hosts(of: item)
        for (index, target) in targets.enumerated() {
            if let closeness = hosts.compactMap({ Closeness(itemHost: $0, target: target) }).min() { return (index, closeness) }
        }
        return nil
    }

    /// `items` for the sites `identifiers` name: the logins that match, the more specific identifier first, then the
    /// closer match, then favorites, then by name; and the rest by favorite then name. With no identifiers every item is
    /// in `rest`.
    static func order(_ items: [ChaaviItem], for identifiers: [String]) -> (matches: [ChaaviItem], rest: [ChaaviItem]) {
        let targets = identifiers.compactMap(host(of:))
        func before(_ a: ChaaviItem, _ b: ChaaviItem) -> Bool {
            a.favorite != b.favorite ? a.favorite : a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
        var matched: [(item: ChaaviItem, fit: (target: Int, closeness: Closeness))] = []
        var rest: [ChaaviItem] = []
        for item in items {
            if let fit = fit(of: item, to: targets) { matched.append((item, fit)) } else { rest.append(item) }
        }
        matched.sort { a, b in
            (a.fit.target, a.fit.closeness.rawValue) != (b.fit.target, b.fit.closeness.rawValue)
                ? (a.fit.target, a.fit.closeness.rawValue) < (b.fit.target, b.fit.closeness.rawValue)
                : before(a.item, b.item)
        }
        return (matched.map(\.item), rest.sorted(by: before))
    }

    /// Whether `item` fits a search `query` by name, username or site; an empty query fits all.
    static func matches(_ item: ChaaviItem, query: String) -> Bool {
        let words = query.split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return true }
        let haystack = ([item.name, item.login?.username].compactMap { $0 } + hosts(of: item)).joined(separator: " ")
        return words.allSatisfy { haystack.localizedStandardContains($0) }
    }
}
