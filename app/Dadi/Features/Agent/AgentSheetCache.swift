import Foundation

/// AgentSheetCache is what the agent sheet last read for each agent, held for the app's run so the sheet opens on it at once
/// and reads again behind it: the routines, the wakes it had listed (with the cursor before them) and each wake's entries.
@MainActor
final class AgentSheetCache {
    /// The wakes a sheet listed and where the next older page starts.
    struct Wakes {
        let wakes: [WakeSummary]
        let nextBefore: WakeCursor?
    }

    /// The one cache every agent sheet shares.
    static let shared = AgentSheetCache()

    /// How many wakes' entries it holds before it starts again.
    private static let detailLimit = 200

    /// Each agent's routines and reminders, by agent id.
    var routines: [String: Routines] = [:]
    /// Each agent's listed wakes, by agent id.
    var wakes: [String: Wakes] = [:]
    /// Each wake's entries, by wake id.
    private(set) var details: [String: WakeDetail] = [:]

    /// Keeps a wake's entries.
    func keep(_ detail: WakeDetail, for wakeId: String) {
        if details.count >= Self.detailLimit { details.removeAll(keepingCapacity: true) }
        details[wakeId] = detail
    }
}
