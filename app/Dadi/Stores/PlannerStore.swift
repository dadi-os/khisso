import Foundation

/// Yaad's plans and tasks for every Planner view: what each reads for a day, a week, a month or Someday, the three writes
/// (tick a task, say whether he is going to a plan and whether he was there), and `changes`, which moves on every
/// announcement from Yaad and on every (re)connect so the views read again when there is something new.
@MainActor
@Observable
final class PlannerStore {
    private let yaad: YaadClient

    /// Moves each time Yaad announces a change and each time its stream (re)connects.
    private(set) var changes = 0

    init(yaad: YaadClient) {
        self.yaad = yaad
    }

    /// The plans that touch `from` to `to`.
    func plans(from: Date, to: Date) async throws -> [Plan] { try await yaad.plans(from: from, to: to) }

    /// The tasks closing on the day `key` (`yyyy-MM-dd`).
    func tasks(on key: String) async throws -> [PlanTask] { try await yaad.tasks(on: key) }

    /// The open tasks with no close.
    func somedayTasks() async throws -> [PlanTask] { try await yaad.somedayTasks() }

    /// The tasks closing on each of `days`, by day key.
    func taskLists(for days: [Date], calendar: Calendar = .current) async throws -> [String: [PlanTask]] {
        try await yaad.taskLists(for: days, calendar: calendar)
    }

    /// Ticks or unticks a task.
    func setDone(_ done: Bool, task: String) async throws {
        _ = try await LocalNotice.watching("task.\(task)", "Couldn’t update the task") { try await yaad.setDone(done, task: task) }
    }

    /// Records whether the owner attended a plan; nil clears the answer.
    func setAttended(_ attended: Bool?, plan: String) async throws {
        _ = try await LocalNotice.watching("attended.\(plan)", "Couldn’t save attendance") { try await yaad.setAttended(attended, plan: plan) }
    }

    /// Records whether the owner is going to a plan; nil clears the answer. Yaad announces nothing for this write, so the store
    /// moves `changes` itself and the views read again.
    func setRsvp(_ rsvp: Rsvp?, plan: String) async throws {
        _ = try await LocalNotice.watching("rsvp.\(plan)", "Couldn’t save your answer") { try await yaad.setRsvp(rsvp, plan: plan) }
        changes += 1
    }

    /// Follows Yaad's change stream until cancelled.
    func follow() async {
        await ReconnectingStream(name: "Yaad", open: yaad.changes).run(connected: { changes += 1 }, received: { _ in changes += 1 })
    }
}
