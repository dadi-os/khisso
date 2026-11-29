import SwiftUI

/// What the Someday sheet holds between reads: the open tasks with no close and the plans with a start but no end, the search,
/// which row is armed for a day, which repeated titles are open, and which ticked rows have finished their strike and left.
@MainActor
@Observable
final class SomedayModel {
    /// How long a ticked row stays struck through before it collapses away.
    static let strike: Duration = .milliseconds(700)

    private(set) var tasks: [PlanTask] = []
    private(set) var plans: [Plan] = []
    /// True once the first read finished.
    private(set) var loaded = false
    /// Why the last read failed.
    private(set) var error: String?
    /// When the shown data last arrived.
    private(set) var readAt: Date?
    var query = ""
    /// The task waiting for a day from the strip.
    var armed: String?
    /// The repeated-title groups that are open.
    var open: Set<String> = []
    /// The ticked tasks whose rows have collapsed.
    private(set) var finished: Set<String> = []

    /// What the sheet shows before it has rows.
    var phase: LoadPhase { LoadPhase(loaded: loaded, error: error, isEmpty: tasks.isEmpty && plans.isEmpty) }

    /// Reads the tasks and loose plans again; the last answer stays when a read fails.
    func load(_ planner: PlannerStore, ticker: TaskTicker) async {
        let today = Calendar.current.startOfDay(for: .now)
        guard let end = Calendar.current.date(byAdding: .day, value: SomedaySheet.lookAheadDays, to: today) else { return }
        do {
            async let t = planner.somedayTasks()
            async let p = planner.plans(from: today, to: end)
            let (fetchedTasks, fetchedPlans) = try await (t, p)
            ticker.settle()
            tasks = fetchedTasks
            plans = PlanFilter.loose(fetchedPlans)
            error = nil
            loaded = true
            readAt = .now
        } catch is CancellationError {
            return
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// Takes a ticked task's row away once its strike has been seen.
    func finish(_ id: String) { finished.insert(id) }

    /// Brings a task's row back after Undo.
    func restore(_ id: String) { finished.remove(id) }

    /// The open tasks that match the search, with a ticked one kept until its strike is done.
    func shownTasks(keeper: (PlanTask) -> String?, isDone: (PlanTask) -> Bool) -> [PlanTask] {
        tasks.filter { task in
            !(finished.contains(task.id) && isDone(task)) && SomedayBoard.matches(title: task.title, keeper: keeper(task), query: query)
        }
    }

    /// The loose plans that match the search.
    func shownPlans(keeper: (Plan) -> String?) -> [Plan] {
        plans.filter { SomedayBoard.matches(title: $0.title, keeper: keeper($0), query: query) }
    }
}
