import CryptoKit
import Foundation
import WebKit

/// Where a space keeps its cookies, storage and cache on this device: one WebKit data store per workspace, named by a UUID
/// that is derived from the workspace id, so a space finds its own sign-ins again and no other space sees them.
enum WebProfile {
    /// The data store identifier of workspace `id`: the first 16 bytes of SHA-256 of `dadi-workspace:<id>` with the version
    /// (name-based, 5) and variant bits set.
    static func identifier(for workspace: String) -> UUID {
        var bytes = Array(SHA256.hash(data: Data("dadi-workspace:\(workspace)".utf8)).prefix(16))
        bytes[6] = (bytes[6] & 0x0F) | 0x50
        bytes[8] = (bytes[8] & 0x3F) | 0x80
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7], bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }

    /// Removes what workspace `id` kept on this phone (its cookies, storage and cache), once the workspace is gone. Nothing to do
    /// for a space that never opened a page here.
    @MainActor
    static func erase(workspace id: String) async {
        try? await WKWebsiteDataStore.remove(forIdentifier: identifier(for: id))
    }

    /// The search a line that is no address goes to.
    static let search = "https://www.google.com/search"

    /// The page a line typed in the address field means, as Safari reads it: an address with a scheme, a bare host (`piazza.com/class`),
    /// `localhost:3000`, an IP or a name on this network (`.dadi`, `.local`, `.lan`, which are plain http), else a search on Google.
    /// Nil for an empty line.
    static func destination(for text: String) -> URL? {
        let typed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !typed.isEmpty else { return nil }
        let searching = { () -> URL? in
            var search = URLComponents(string: Self.search)!
            search.queryItems = [URLQueryItem(name: "q", value: typed)]
            return search.url
        }
        if typed.contains(where: \.isWhitespace) {
            return typed.range(of: #"^https?://\S+$"#, options: [.regularExpression, .caseInsensitive]) != nil ? URL(string: typed) : searching()
        }
        if typed.range(of: #"^[a-z][a-z0-9+.-]*:"#, options: [.regularExpression, .caseInsensitive]) != nil,
           typed.range(of: #"^[^\s/:]+:\d+(/|$|\?|#)"#, options: .regularExpression) == nil {
            guard let url = URL(string: typed), let scheme = url.scheme?.lowercased(), ["http", "https", "file", "about"].contains(scheme) else { return searching() }
            return url
        }
        let host = typed.hasPrefix("[") ? String(typed.prefix { $0 != "]" }) + "]" : String(typed.prefix { !"/:?#".contains($0) })
        guard isHost(host) else { return searching() }
        return URL(string: (isPrivate(host) ? "http://" : "https://") + typed) ?? searching()
    }

    private static func isHost(_ host: String) -> Bool {
        host == "localhost" || isIPv4(host) || (host.hasPrefix("[") && host.hasSuffix("]"))
            || host.range(of: #"^([a-z0-9]([a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,}$"#, options: [.regularExpression, .caseInsensitive]) != nil
    }

    private static func isIPv4(_ host: String) -> Bool { host.range(of: #"^\d{1,3}(\.\d{1,3}){3}$"#, options: .regularExpression) != nil }

    /// Hosts reached over plain http because they are on this phone's network.
    private static func isPrivate(_ host: String) -> Bool {
        host == "localhost" || isIPv4(host) || host.hasPrefix("[") || host.range(of: #"\.(dadi|local|localhost|lan)$"#, options: [.regularExpression, .caseInsensitive]) != nil
    }
}
