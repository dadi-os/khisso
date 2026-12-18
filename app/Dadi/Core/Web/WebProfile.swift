import CryptoKit
import Foundation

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

    /// The page a line typed in the address field means: an address with a scheme, a bare host (`piazza.com/class`) as https,
    /// anything else a search.
    static func destination(for text: String) -> URL? {
        let typed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !typed.isEmpty else { return nil }
        if let url = URL(string: typed), let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https", url.host() != nil { return url }
        if !typed.contains(" "), let host = typed.split(separator: "/").first, host.contains("."), let url = URL(string: "https://" + typed) { return url }
        var search = URLComponents(string: "https://www.google.com/search")!
        search.queryItems = [URLQueryItem(name: "q", value: typed)]
        return search.url
    }
}
