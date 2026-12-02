import Foundation

/// AgentSheetCache is what the agent sheet last read for each agent, held for the app's run so the sheet opens on it at once
/// and reads again behind it: the reminders.
@MainActor
final class AgentSheetCache {
    /// The one cache every agent sheet shares.
    static let shared = AgentSheetCache()

    /// Each agent's reminders, by agent id.
    var reminders: [String: [Reminder]] = [:]
}
