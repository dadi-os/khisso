import SwiftUI

/// PlanTaskSheet is a task's popover, in the app's popover language and closed with a swipe down: the title over where it
/// stands ("Past due by 5 days", "Closes Fri 11:59 PM · in 2 days", "Done"), then Opens, Closes, Course, Owner and Last
/// confirmed, the actions Mark done (or Take back) and Message agent, and its notes.
struct PlanTaskSheet: View {
    let task: PlanTask
    let actions: PlannerActions

    var body: some View {
        let now = actions.clock.now
        let done = actions.ticker.isDone(task)
        let status = PlanTime.taskStatus(task.marked(done: done), now: now)
        let agent = actions.agent(for: task.owner)
        let notes = task.body.flatMap { $0.isEmpty ? nil : $0 }
        let opens = Self.opens(task)
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.x3) {
                PopoverHeader(symbol: done ? "checkmark.circle" : "circle", title: task.title, description: status.label)
                if opens != nil || task.closesAt != nil || task.hub != nil || agent != nil || task.verifiedAt != nil {
                    PopoverCard {
                        if let opens { PopoverFact(label: "Opens") { Text(opens) } }
                        if let close = task.closesAt {
                            PopoverFact(label: "Closes") {
                                Text("\(close.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())) \(Phrase.clock(close))")
                                    .foregroundStyle(status.tone == .late ? Color.lateInk : .ink)
                            }
                        }
                        if let hub = task.hub { PopoverFact(label: "Course") { Text(hub.title) } }
                        if let agent { PopoverFact(label: "Owner") { KeeperName(agent: agent, actions: actions) } }
                        if let seen = task.verifiedAt { PopoverFact(label: "Last confirmed") { Text(RelativeAge.text(seen, now: now)) } }
                    }
                }
                HStack(spacing: Spacing.x2) {
                    button(done ? "Take back" : "Mark done", symbol: done ? "arrow.uturn.backward" : "checkmark.circle") { actions.tick(task, done: !done) }
                    if agent != nil { button("Message agent", symbol: "bubble.left") { actions.messageOwner(task.owner) } }
                }
                .controlSize(.large)
                if let failure = actions.ticker.failure, failure.id == task.id { ProblemLabel("Couldn’t save: \(failure.message)") }
                if let notes {
                    PopoverCard(title: "Notes") {
                        Text(notes).font(.subheadline).foregroundStyle(.ink).frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, Spacing.x1)
                    }
                }
            }
            .padding(.horizontal, Spacing.x5)
            .padding(.vertical, Spacing.x6)
            .popoverContent()
        }
        .scrollBounceBehavior(.basedOnSize)
        .dadiAnimation(Motion.settle, value: done)
        .popoverPresentation()
    }

    private func button(_ title: String, symbol: String, run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Label(title, systemImage: symbol).fontWeight(.semibold).foregroundStyle(.ink).frame(maxWidth: .infinity)
        }
        .buttonStyle(.glass)
    }

    /// The date a task opens, from its YYYY-MM-DD, as "Fri, Nov 20".
    static func opens(_ task: PlanTask, calendar: Calendar = .current) -> String? {
        guard let key = task.opensOn, key.count == 10, let date = calendar.date(from: DateComponents(year: Int(key.prefix(4)), month: Int(key.dropFirst(5).prefix(2)), day: Int(key.suffix(2)))) else { return nil }
        return date.formatted(Date.FormatStyle(locale: calendar.locale ?? .current, calendar: calendar, timeZone: calendar.timeZone).weekday(.abbreviated).month(.abbreviated).day())
    }
}
