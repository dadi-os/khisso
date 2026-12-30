import SwiftUI

/// PlanTaskSheet is a task's popover, in the app's popover language (Chaavi's item) and closed with a swipe down: the title
/// over where it stands ("Past due by 5 days", "Closes Fri 11:59 PM · in 2 days", "Done"; an ask waiting on its agent under
/// it), its actions as a row of glass buttons (check off or take back, message the agent, schedule), one card of its facts
/// (Opens, Closes, Course, Owner, Last confirmed), and its notes. Schedule opens a card with a date and "Ask <agent>", which
/// asks the agent that keeps the task for that day as the owner.
struct PlanTaskSheet: View {
    let task: PlanTask
    let actions: PlannerActions

    @Environment(SomedayAsks.self) private var asks
    /// The date card is showing.
    @State private var picking = false
    @State private var day = Date.now

    var body: some View {
        let now = actions.clock.now
        let done = actions.ticker.isDone(task)
        let status = PlanTime.taskStatus(task.marked(done: done), now: now)
        let agent = actions.agent(for: task.owner)
        let asked = asks.pending(for: task.id, at: now)?.text
        ScrollView {
            VStack(spacing: Spacing.x4) {
                PopoverHeader(symbol: done ? "checkmark.circle" : "circle", title: task.title, description: [status.label, asked].compactMap { $0 }.joined(separator: "\n"))
                buttons(done: done, agent: agent)
                if picking, let agent, !done { schedule(agent: agent, now: now) }
                if let failure = actions.ticker.failure, failure.id == task.id { ProblemLabel("Couldn’t save: \(failure.message)") }
                if let problem = asks.problem { ProblemLabel(problem) }
                facts(status: status, agent: agent, now: now)
                if let notes = task.body, !notes.isEmpty {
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
        .dadiAnimation(Motion.settle, value: picking)
        .sensoryFeedback(.done, trigger: asks.sent)
        .onAppear {
            day = actions.clock.calendar.date(byAdding: .day, value: 1, to: actions.clock.today) ?? actions.clock.today
            if actions.pickingDay == task.id { (picking, actions.pickingDay) = (true, nil) }
        }
        .popoverPresentation()
    }

    /// Check off or take back, message the agent and schedule, as glass buttons under the header.
    private func buttons(done: Bool, agent: String?) -> some View {
        HStack(spacing: Spacing.x4) {
            Button { actions.tick(task, done: !done) } label: { Image(systemName: done ? "arrow.uturn.backward" : "checkmark") }
                .accessibilityLabel(done ? "Take back" : "Check off")
            if agent != nil {
                Button { actions.messageOwner(task.owner) } label: { Image(systemName: "bubble.left") }
                    .accessibilityLabel("Message agent")
                if !done {
                    Button { picking.toggle() } label: { Image(systemName: "calendar.badge.clock") }
                        .accessibilityLabel("Schedule")
                        .accessibilityAddTraits(picking ? .isSelected : [])
                }
            }
        }
        .planSheetButtons()
    }

    /// A date and the ask that sends it to the agent.
    private func schedule(agent: String, now: Date) -> some View {
        PopoverCard {
            DatePicker("Day", selection: $day, in: actions.clock.today..., displayedComponents: .date)
                .font(.subheadline)
                .foregroundStyle(.inkMuted)
                .padding(.vertical, Spacing.x2)
            Hairline()
            Button("Ask \(actions.name(of: agent))") {
                actions.schedule(task, on: actions.clock.calendar.startOfDay(for: day), asks: asks)
                picking = false
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.sageDeep)
            .frame(maxWidth: .infinity, minHeight: 44)
        }
        .transition(.opacity)
    }

    /// The task's facts as one card; nothing when it has none.
    @ViewBuilder
    private func facts(status: TaskStatus, agent: String?, now: Date) -> some View {
        let rows = factRows(status: status, agent: agent, now: now)
        if !rows.isEmpty {
            PopoverCard {
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    PopoverFact(label: row.label) { row.value }.padding(.vertical, Spacing.x2)
                    if index < rows.count - 1 { Hairline() }
                }
            }
        }
    }

    private func factRows(status: TaskStatus, agent: String?, now: Date) -> [(label: String, value: AnyView)] {
        var rows: [(label: String, value: AnyView)] = []
        if let opens = Self.opens(task) { rows.append(("Opens", AnyView(Text(opens)))) }
        if let close = task.closesAt {
            let when = "\(close.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())) \(Phrase.clock(close))"
            rows.append(("Closes", AnyView(Text(when).foregroundStyle(status.tone == .late ? Color.lateInk : .ink))))
        }
        if let hub = task.hub { rows.append(("Course", AnyView(Text(hub.title)))) }
        if let agent { rows.append(("Owner", AnyView(KeeperName(agent: agent, actions: actions)))) }
        if let seen = task.verifiedAt { rows.append(("Last confirmed", AnyView(Text(RelativeAge.text(seen, now: now))))) }
        return rows
    }

    /// The date a task opens, from its YYYY-MM-DD, as "Fri, Nov 20".
    static func opens(_ task: PlanTask, calendar: Calendar = .current) -> String? {
        guard let key = task.opensOn, key.count == 10, let date = calendar.date(from: DateComponents(year: Int(key.prefix(4)), month: Int(key.dropFirst(5).prefix(2)), day: Int(key.suffix(2)))) else { return nil }
        return date.formatted(Date.FormatStyle(locale: calendar.locale ?? .current, calendar: calendar, timeZone: calendar.timeZone).weekday(.abbreviated).month(.abbreviated).day())
    }
}

extension View {
    /// Styles a row of a Planner popover's actions as Chaavi's item draws its own: large glass circles in the accent ink.
    func planSheetButtons() -> some View {
        font(.body.weight(.medium))
            .foregroundStyle(.sageDeep)
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .controlSize(.large)
    }
}
