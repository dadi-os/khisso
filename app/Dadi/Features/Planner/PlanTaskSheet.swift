import SwiftUI

/// A task's sheet in the shared detail anatomy: its situation ("Past due by 5 days", "Closes Fri 11:59 PM · in 2
/// days"), then Opens, Closes, Done, Course, Owner and Last confirmed, and the actions Mark done and Message agent.
struct PlanTaskSheet: View {
    let task: PlanTask
    let actions: PlannerActions

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            content(now: context.date)
        }
    }

    private func content(now: Date) -> some View {
        let done = actions.ticker.isDone(task)
        let shown = task.marked(done: done)
        let status = PlanTime.taskStatus(shown, now: now)
        let agent = actions.agent(for: task.owner)
        let tone: SituationTone = switch status.tone {
        case .done: .live
        case .late: .late
        case .soon, .open: .wait
        case .none: .rest
        }
        let items: [RailItem] = [.action(title: done ? "Take back" : "Mark done", symbol: done ? "arrow.uturn.backward" : "checkmark.circle", emphasis: !done) {
            actions.ticker.tick(id: task.id, title: task.title, done: !done)
        }] + (agent == nil ? [] : [.action(title: "Message agent", symbol: "bubble.left") { actions.messageOwner(task.owner) }])
        let notes = task.body.flatMap { $0.isEmpty ? nil : $0 }
        return DetailSheet(title: task.title, hasSections: notes != nil) {
            SituationLine(tone: tone, text: status.label, done: done)
        } facts: {
            if let opens = Self.opens(task) { FactRow(label: "Opens", value: opens) }
            if let close = task.closesAt { FactRow(label: "Closes", value: "\(close.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())) \(Phrase.clock(close))", late: status.tone == .late) }
            if done { FactRow(label: "Done", value: "Yes") }
            if let hub = task.hub { FactRow(label: "Course", value: hub.title) }
            if let agent { FactRow(label: "Owner") { KeeperName(agent: agent, actions: actions) } }
            if let seen = task.verifiedAt { FactRow(label: "Last confirmed", value: Phrase.agoPhrase(now.timeIntervalSince(seen))) }
        } rail: {
            ActionRail(items: items)
        } sections: {
            if let notes { InsetCard(title: "Notes") { Text(notes).font(.callout).foregroundStyle(.ink) } }
        }
    }

    /// The date a task opens, from its YYYY-MM-DD, as "Fri, Nov 20".
    static func opens(_ task: PlanTask, calendar: Calendar = .current) -> String? {
        guard let key = task.opensOn, key.count == 10, let date = calendar.date(from: DateComponents(year: Int(key.prefix(4)), month: Int(key.dropFirst(5).prefix(2)), day: Int(key.suffix(2)))) else { return nil }
        return date.formatted(Date.FormatStyle(locale: calendar.locale ?? .current, calendar: calendar, timeZone: calendar.timeZone).weekday(.abbreviated).month(.abbreviated).day())
    }
}
