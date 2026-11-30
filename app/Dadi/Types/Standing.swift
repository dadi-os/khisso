import Foundation

/// What the agent's newest human-thread message leaves open, as Hath's `presence.standing` says it: parked on Ankur's
/// answer, or blocked. A newer message from Ankur, `done` or no status leaves nothing open, and Hath sends null.
struct Standing: Decodable, Equatable, Sendable, Hashable {
    /// How a standing reads: waiting on an answer, or blocked.
    enum Kind: String, Decodable, Equatable, Sendable, Hashable {
        case needsInput = "needs_input"
        case blocked
    }

    let kind: Kind
    let seq: Int
    /// The message, clipped by Hath to 400 characters.
    let content: String
    let at: Date

    private enum CodingKeys: String, CodingKey { case status, seq, content, at }

    init(kind: Kind, seq: Int, content: String, at: Date) {
        self.kind = kind
        self.seq = seq
        self.content = content
        self.at = at
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = try c.decode(Kind.self, forKey: .status)
        seq = try c.decode(Int.self, forKey: .seq)
        content = try c.decode(String.self, forKey: .content)
        at = try c.decodeInstant(forKey: .at)
    }
}
