import Foundation

extension ChaaviItem {
    /// How long an item goes unused before it counts as stale, for cleanup.
    static let staleAfter: TimeInterval = 90 * 86_400

    /// The compact age a row ends with ("3h", "2mo"), or "Never" when its secret has not been used.
    func usedAge(now: Date = .now) -> String {
        lastUsed.map { RelativeAge.span($0.at.timeIntervalSince(now)) } ?? "Never"
    }

    /// Whether it was never used, or not within `staleAfter`.
    func isStale(now: Date = .now) -> Bool {
        lastUsed.map { now.timeIntervalSince($0.at) > Self.staleAfter } ?? true
    }

    /// The detail's facts about its use: when ("3h ago", "Never") and, once used, by whom and how.
    func usedFacts(now: Date = .now) -> [(label: String, value: String)] {
        guard let lastUsed else { return [(label: "Last used", value: "Never")] }
        return [(label: "Last used", value: RelativeAge.text(lastUsed.at, now: now)), (label: "Used by", value: "\(lastUsed.actor) \u{B7} \(lastUsed.action)")]
    }
}
