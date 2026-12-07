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

/// What Ankur can do with a plan or task from anywhere on the Planner: tick a task, say whether he is going to a plan and
/// whether he attended it (both saved to Yaad directly; no agent is asked), message the agent that keeps either, and open
/// directions to a plan's place. Outcomes are said where they happen and posted to the notice stream; nothing is a toast.
@MainActor
@Observable
final class PlannerActions {
    /// What Ankur has answered about a plan that Yaad has not yet reported back: each answer he has touched, set or cleared.
    private struct Answer {
        var attended: Bool??
        var rsvp: Rsvp??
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
    /// Why the last answer about a plan (going, attended) was not saved.
    private(set) var answerFailure: String?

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

    /// `plan` with Ankur's unsaved answers over it.
    func shown(_ plan: Plan) -> Plan {
        guard let answer = answers[plan.id] else { return plan }
        let attended = answer.attended.map { plan.answered(attended: $0) } ?? plan
        return answer.rsvp.map { attended.answered(rsvp: $0) } ?? attended
    }

    /// `plans` with each unsaved answer over it.
    func shown(_ plans: [Plan]) -> [Plan] {
        plans.map(shown)
    }

    /// Records whether Ankur attended `plan` (nil clears it), on screen at once and put back if it is not saved; a failure
    /// stays as a line on the page and in the plan's popover until the next answer, and is posted to the notice stream. A
    /// shake takes it back.
    func setAttended(_ attended: Bool?, on plan: Plan) {
        let before = shown(plan).attended
        if before != attended {
            notices.undo.record(key: "attended-\(plan.id)", name: attended == nil ? "Clear Attendance" : attended == true ? "Attended" : "Didn’t Attend") { [weak self] in
                self?.save(plan, what: "attendance", show: { $0.attended = .some(before) }) { try await $0.setAttended(before, plan: plan.id) }
            } redo: { [weak self] in
                self?.save(plan, what: "attendance", show: { $0.attended = .some(attended) }) { try await $0.setAttended(attended, plan: plan.id) }
            }
        }
        save(plan, what: "attendance", show: { $0.attended = .some(attended) }) { try await $0.setAttended(attended, plan: plan.id) }
    }

    /// Records whether Ankur is going to `plan` (nil clears it), the same way: on screen at once, put back with the reason
    /// if Yaad refuses it (a plan that has ended takes no yes or no), and taken back by a shake.
    func setGoing(_ rsvp: Rsvp?, on plan: Plan) {
        let before = shown(plan).rsvp
        if before != rsvp {
            notices.undo.record(key: "going-\(plan.id)", name: rsvp == nil ? "Clear Answer" : rsvp == .yes ? "Going" : "Not Going") { [weak self] in
                self?.save(plan, what: "your answer", show: { $0.rsvp = .some(before) }) { try await $0.setRsvp(before, plan: plan.id) }
            } redo: { [weak self] in
                self?.save(plan, what: "your answer", show: { $0.rsvp = .some(rsvp) }) { try await $0.setRsvp(rsvp, plan: plan.id) }
            }
        }
        save(plan, what: "your answer", show: { $0.rsvp = .some(rsvp) }) { try await $0.setRsvp(rsvp, plan: plan.id) }
    }

    /// Shows an answer at once and writes it, putting back what showed before, with the reason, if it is not saved.
    private func save(_ plan: Plan, what: String, show: (inout Answer) -> Void, write: @escaping (PlannerStore) async throws -> Void) {
        let before = answers[plan.id]
        withAnimation(Motion.fast) {
            show(&answers[plan.id, default: Answer()])
            answerFailure = nil
        }
        Task {
            do {
                try await write(store)
            } catch {
                withAnimation(Motion.settle) {
                    answers[plan.id] = before
                    answerFailure = "Couldn’t save \(what): \(error.localizedDescription)"
                }
                notices.post(Notice(key: "answer-failed-\(plan.id)", title: "Couldn’t save \(what)", detail: "\(plan.title): \(error.localizedDescription)", symbol: "exclamationmark.triangle.fill", failure: true))
            }
        }
    }

    /// Drops the answers Yaad now reports itself, once a reload has them.
    func settle(_ plans: [Plan]) {
        for plan in plans {
            guard var answer = answers[plan.id] else { continue }
            if answer.attended == .some(plan.attended) { answer.attended = nil }
            if answer.rsvp == .some(plan.rsvp) { answer.rsvp = nil }
            answers[plan.id] = answer.attended == nil && answer.rsvp == nil ? nil : answer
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
