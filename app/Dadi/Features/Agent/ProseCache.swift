import Foundation

/// ProseCache keeps each agent text the sheet has parsed under the key its view gives (an entry, a reminder, a charter), so a
/// text is parsed once, off the main thread, and a row that opens again draws at once. It forgets everything past `limit`.
@MainActor
final class ProseCache {
    /// The one cache the sheet's texts share for the app's run.
    static let shared = ProseCache()

    /// How many texts it holds before it starts again.
    private static let limit = 400

    private var parsed: [String: (source: String, blocks: [ProseBlock])] = [:]

    /// The blocks parsed for `key`, when they were parsed from this same `source`.
    func blocks(key: String, source: String) -> [ProseBlock]? {
        guard let hit = parsed[key], hit.source == source else { return nil }
        return hit.blocks
    }

    /// Parses `source` on a background thread and keeps it under `key`.
    func parse(key: String, source: String) async -> [ProseBlock] {
        if let hit = blocks(key: key, source: source) { return hit }
        let blocks = await Task.detached(priority: .userInitiated) { ProseBlock.parse(source) }.value
        if parsed.count >= Self.limit { parsed.removeAll(keepingCapacity: true) }
        parsed[key] = (source, blocks)
        return blocks
    }
}
