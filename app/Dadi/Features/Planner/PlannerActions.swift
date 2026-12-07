import SwiftUI
import UIKit

/// What the Planner page has up: the Due checklist, the month, Someday, the all-day plans behind `+N`, or a plan or a task.
enum PlannerSheet: Identifiable, Equatable {
    case due
    case goTo
    case someday
    case more
    case plan(Plan)
    case task(PlanTask)

    var id: String {
        switch self {
        case .due: "due"
        case .goTo: "goTo"
        case .someday: "someday"
        case .more: "more"
        case .plan(let plan): "plan:\(plan.id)"
        case .task(let task): "task:\(task.id)"
        }
    }
}

/// A plan or task opened over another Planner popover (a task from the Checklist, a plan from the `+N` list).
enum PlannerDetail: Identifiable, Equatable {
    case plan(Plan)
    case task(PlanTask)

    var id: String {
        switch self {
        case .plan(let plan): "plan:\(plan.id)"
        case .task(let task): "task:\(task.id)"
        }
    }
}

/// What Ankur can do with a plan or task from anywhere on the Planner: tick a task, say whether he attended a plan,
/// message the agent that keeps either (RSVP only opens that chat with his answer ready; it never writes), and
/// open directions to a plan's place. Outcomes are said where they happen and posted to the notice stream; nothing is a toast.
@MainActor
@Observable
final class PlannerActions {
    private struct Answer {
        let value: Bool?
    }

    let ticker: TaskTicker
    /// The Planner's one clock, which every view that says a time reads.
    let clock: PlannerClock
    private let store: PlannerStore
    private let notices: Notices
    private let message: (String, String?) -> Void
    private let reachable: (String) -> Bool
    private let nameOf: (String) -> String
    private var answers: [String: Answer] = [:]

    /// The popover the page has up.
    var sheet: PlannerSheet?
    /// The task whose popover opens with its date picker showing, as its menu's Pick a day asks.
    var pickingDay: String?
    /// Why the last attendance answer was not saved.
    private(set) var attendedFailure: String?

    /// - Parameters:
    ///   - message: opens the thread of the agent with this id, with the text ready in its composer when given.
    ///   - reachable: whether an agent is still running.
    ///   - nameOf: an agent's name for display.
    init(store: PlannerStore, notices: Notices, clock: PlannerClock = PlannerClock(), message: @escaping (String, String?) -> Void, reachable: @escaping (String) -> Bool, nameOf: @escaping (String) -> String) {
        self.store = store
        self.notices = notices
        self.clock = clock
        self.message = message
        self.reachable = reachable
        self.nameOf = nameOf
        ticker = TaskTicker { id, done in try await store.setDone(done, task: id) }
        ticker.reported = { failure in
            notices.post(Notice(key: "task-failed-\(failure.id)", title: "Couldn’t update the task", detail: "\(failure.title): \(failure.message)", symbol: "exclamationmark.triangle.fill", failure: true))
        }
    }

    /// The agent to message about something owned by `owner`; nil for a source and for a retired agent.
    func agent(for owner: String) -> String? {
        PlanOwner.agent(owner, active: reachable)
    }

    /// An agent's name for display.
    func name(of agent: String) -> String {
        nameOf(agent)
    }

    /// Ticks `task` or takes the tick back, on screen at once, and records it in the undo ledger (a shake takes it back); a
    /// tick is posted to the notice stream, whose Undo is the same record. `undone` and `redone` run after the ledger's tick
    /// each way, for a list that places the row itself (Someday).
    func tick(_ task: PlanTask, done: Bool, noticeKey: String? = nil, undone: @escaping @MainActor () -> Void = {}, redone: @escaping @MainActor () -> Void = {}) {
        ticker.tick(id: task.id, title: task.title, done: done)
        let key = "task-\(task.id)"
        notices.undo.record(key: key, name: done ? "Check Off" : "Take Back") { [ticker] in
            ticker.tick(id: task.id, title: task.title, done: !done)
            undone()
        } redo: { [ticker] in
            ticker.tick(id: task.id, title: task.title, done: done)
            redone()
        }
        guard done else { return }
        notices.post(Notice(key: noticeKey ?? "task-done-\(task.id)", title: "Checked off", detail: task.title, symbol: "checkmark.circle.fill", action: NoticeAction(title: "Undo") { [notices] in
            notices.undo.revert(key, as: "Take Back")
        }))
    }

    /// Opens the thread of the agent that keeps something owned by `owner`, closing whatever popover is up.
    func messageOwner(_ owner: String) {
        guard let agent = agent(for: owner) else { return }
        sheet = nil
        message(agent, nil)
    }

    /// Asks the agent that keeps `task` to schedule it on `day`, as Ankur; the ask shows on the task until it gains that day.
    func schedule(_ task: PlanTask, on day: Date, asks: SomedayAsks) {
        guard let agent = agent(for: task.owner) else { return }
        Task { await asks.ask(task: task.id, title: task.title, agentId: agent, agentName: name(of: agent), day: day, now: clock.now, calendar: clock.calendar) }
    }

    /// Opens the keeping agent's chat with `Please move "…" to Someday.` ready, for Ankur to send.
    func askSomeday(_ task: PlanTask) {
        guard let agent = agent(for: task.owner) else { return }
        sheet = nil
        message(agent, "Please move \"\(SomedayAsks.cleanTitle(task.title))\" to Someday.")
    }

    /// Opens the keeping agent's chat with "I'm going to ..." or "I'm not going to ..." ready, for Ankur to send.
    func tell(_ plan: Plan, going: Bool, calendar: Calendar = .current) {
        guard let agent = agent(for: plan.owner) else { return }
        sheet = nil
        message(agent, Self.rsvpMessage(plan, going: going, calendar: calendar))
    }

    /// "I'm going to Study block on Fri, Nov 20" or "I'm not going to ...".
    static func rsvpMessage(_ plan: Plan, going: Bool, calendar: Calendar = .current) -> String {
        let day = plan.startAt.formatted(Date.FormatStyle(locale: calendar.locale ?? .current, calendar: calendar, timeZone: calendar.timeZone).weekday(.abbreviated).month(.abbreviated).day())
        return "I’m \(going ? "going" : "not going") to \(plan.title) on \(day)"
    }

    /// `plan` with Ankur's unsaved attendance answer over it.
    func shown(_ plan: Plan) -> Plan {
        answers[plan.id].map { plan.answered(attended: $0.value) } ?? plan
    }

    /// `plans` with each unsaved attendance answer over it.
    func shown(_ plans: [Plan]) -> [Plan] {
        plans.map(shown)
    }

    /// Records whether Ankur attended `plan` (nil clears it), on screen at once and put back if it is not saved; a failure
    /// stays as a line on the page and in the plan's popover until the next answer, and is posted to the notice stream.
    func setAttended(_ attended: Bool?, on plan: Plan) {
        let before = shown(plan).attended
        if before != attended {
            notices.undo.record(key: "attended-\(plan.id)", name: attended == nil ? "Clear Attendance" : attended == true ? "Attended" : "Didn’t Attend") { [weak self] in
                self?.saveAttended(before, on: plan)
            } redo: { [weak self] in
                self?.saveAttended(attended, on: plan)
            }
        }
        saveAttended(attended, on: plan)
    }

    /// Shows the answer at once and saves it, putting it back with the reason if it is not saved.
    private func saveAttended(_ attended: Bool?, on plan: Plan) {
        withAnimation(Motion.fast) {
            answers[plan.id] = Answer(value: attended)
            attendedFailure = nil
        }
        Task {
            do {
                try await store.setAttended(attended, plan: plan.id)
            } catch {
                let why = "Couldn’t save attendance: \(error.localizedDescription)"
                withAnimation(Motion.settle) {
                    answers[plan.id] = nil
                    attendedFailure = why
                }
                notices.post(Notice(key: "attended-failed-\(plan.id)", title: "Couldn’t save attendance", detail: "\(plan.title): \(error.localizedDescription)", symbol: "exclamationmark.triangle.fill", failure: true))
            }
        }
    }

    /// Drops the answers Yaad now reports itself, once a reload has them.
    func settle(_ plans: [Plan]) {
        for plan in plans where answers[plan.id].map({ $0.value == plan.attended }) == true {
            answers[plan.id] = nil
        }
    }
}

extension View {
    /// Presents a plan or a task over the popover this is in.
    func plannerDetail(_ detail: Binding<PlannerDetail?>, actions: PlannerActions) -> some View {
        sheet(item: detail) { item in
            switch item {
            case .plan(let plan): PlanSheet(plan: plan, actions: actions)
            case .task(let task): PlanTaskSheet(task: task, actions: actions)
            }
        }
    }
}

/// Directions to a place in Apple Maps, from its street address.
enum Directions {
    /// `maps://?daddr=` for `place`'s street address; nil when the place has none or its "address" is a call link.
    static func url(to place: PlanPlace?) -> URL? {
        guard let address = place?.address, !Meeting.isLink(address), var parts = URLComponents(string: "maps://") else { return nil }
        parts.queryItems = [URLQueryItem(name: "daddr", value: address)]
        return parts.url
    }
}

/// When a plan is, in one line: "Fri, Nov 20 · 4:40 PM – 5:15 PM · 35 min", "Fri, Nov 20 · All day", "Nov 21 – 22 · All day".
func planWhen(_ plan: Plan) -> String {
    let day = plan.startAt.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    if plan.allDay { return "\(PlanFilter.spanRange(plan) ?? day) · All day" }
    guard let end = plan.endAt else { return "\(day) · \(Phrase.clock(plan.startAt))" }
    return "\(day) · \(Phrase.clock(plan.startAt)) – \(Phrase.clock(end)) · \(Phrase.duration(end.timeIntervalSince(plan.startAt)))"
}

extension Plan {
    /// The dot a plan carries: muted when declined, tide when it belongs to a course, sage otherwise.
    var tone: Color {
        if declined { return .inkFaint }
        return hub == nil ? .sage : .tide
    }
}

/// How a plan's bar reads: course tide, otherwise sage, muted and dashed when declined.
struct BarLook {
    let fill: Color
    let line: Color
    let ink: Color
    let dashed: Bool

    init(_ plan: Plan) {
        if plan.declined {
            (fill, line, ink, dashed) = (.bone, .inkFaint, .inkMuted, true)
        } else if plan.hub == nil {
            (fill, line, ink, dashed) = (Color.sage.opacity(0.2), .sageLine, .sageText, false)
        } else {
            (fill, line, ink, dashed) = (Color.tide.opacity(0.16), Color.tide.opacity(0.45), .tideText, false)
        }
    }
}
