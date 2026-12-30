import Foundation

/// MessageCache keeps the blocks of every text the app has parsed, under the key its owner gives (a thread's message, a
/// charter, a reminder's note), so a text is parsed once, off the main thread, and is drawn from its blocks from then on.
@MainActor
final class MessageCache {
    /// A text to parse: what it is kept under, its Markdown, and whether its single line breaks are kept.
    struct Entry: Sendable {
        let key: String
        let source: String
        var breaks = false
    }

    /// The one cache for the app's run.
    static let shared = MessageCache()

    /// How many texts it holds before it starts again.
    private static let limit = 4000

    private var held: [String: (source: String, blocks: [MessageBlock])] = [:]

    /// The blocks parsed for `key`, when they were parsed from this same `source`.
    func blocks(_ key: String, _ source: String) -> [MessageBlock]? {
        guard let hit = held[key], hit.source == source else { return nil }
        return hit.blocks
    }

    /// The blocks of `source` under `key`, parsed here and now when they are not held: for a text met too late to prepare.
    func parsed(_ key: String, _ source: String) -> [MessageBlock] {
        if let hit = blocks(key, source) { return hit }
        let blocks = MessageBlock.parse(source)
        held[key] = (source, blocks)
        return blocks
    }

    /// Parses, on a background thread, whichever of `entries` is not held yet; returns at once when all are.
    func prepare(_ entries: [Entry]) async {
        let missing = entries.filter { blocks($0.key, $0.source) == nil }
        guard !missing.isEmpty else { return }
        let parsed = await Task.detached(priority: .userInitiated) { missing.map { MessageBlock.parse($0.source, breaks: $0.breaks) } }.value
        if held.count + missing.count > Self.limit { held.removeAll(keepingCapacity: true) }
        for (entry, blocks) in zip(missing, parsed) { held[entry.key] = (entry.source, blocks) }
    }
}
