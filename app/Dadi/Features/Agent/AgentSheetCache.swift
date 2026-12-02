import Foundation

/// AgentSheetCache is what the agent sheet last read for each agent, held for the app's run so the sheet opens on it at once
/// and reads again behind it: the reminders and when it was last active.
@MainActor
final class AgentSheetCache {
    /// The one cache every agent sheet shares.
    static let shared = AgentSheetCache()

    /// Each agent's reminders, by agent id.
    var reminders: [String: [Reminder]] = [:]
    /// Each agent's last activity, from its newest work, by agent id.
    var lastActive: [String: LastActive] = [:]
}
