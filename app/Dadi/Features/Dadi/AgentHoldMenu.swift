import Foundation

/// AgentHoldMenu is the menu a hold on a pinned tile or a list row opens, the same for both: the thread and the agent's details
/// first, then Mark as Read while replies wait, then Stop while the agent works or waits (it asks first). This is the only place
/// Stop lives: never in the agent's sheet.
enum AgentHoldMenu {
    /// The menu's sections for `entry`, for a HoldCell.
    @MainActor static func sections(_ entry: AgentEntry, open: @escaping (String) -> Void, details: @escaping (String) -> Void, markRead: @escaping (String) -> Void, stop: @escaping (AgentEntry) -> Void) -> [[HoldItem]] {
        [
            [
                HoldItem(title: "Open Thread", symbol: "bubble.left.and.text.bubble.right") { open(entry.id) },
                HoldItem(title: "Agent Details", symbol: "info.circle") { details(entry.id) },
            ],
            entry.unread > 0 ? [HoldItem(title: "Mark as Read", symbol: "envelope.open") { markRead(entry.id) }] : [],
            entry.presence.state != .idle ? [HoldItem(title: "Stop", symbol: "stop.circle", destructive: true) { stop(entry) }] : [],
        ]
    }
}
