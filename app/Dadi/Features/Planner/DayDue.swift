import SwiftUI

/// What the day's tasks ask of Ankur, under its plans: the open ones as rows with a ring to tick, so ticking a task is one
/// tap from the Day, and on today a button to the Checklist naming how many are past due. A day with none shows nothing.
struct DayDue: View {
    let tasks: [PlanTask]
    let day: Date
    let actions: PlannerActions
    /// Opens the Checklist.
    let showChecklist: () -> Void

    var body: some View {
        let groups = TaskLogic.groups(actions.ticker.placed(tasks), on: day)
        let today = Calendar.current.isDateInToday(day)
        if !groups.open.isEmpty || (today && !groups.pastDue.isEmpty) {
            VStack(alignment: .leading, spacing: Spacing.x2) {
                HStack {
                    Text("Due").font(.headline)
                    Text("\(groups.open.count)").font(.headline).foregroundStyle(.inkMuted).contentTransition(.numericText())
                    Spacer()
                    if today, !groups.pastDue.isEmpty {
                        Button(action: showChecklist) { Label("\(groups.pastDue.count) past due", systemImage: "chevron.right").labelStyle(.titleAndIcon).font(.footnote.weight(.semibold)) }
                            .buttonStyle(.glass)
                            .tint(.lateInk)
                    }
                }
                ForEach(groups.open) { task in
                    let done = actions.ticker.isDone(task)
                    ChecklistRow(task: task, done: done, now: .now, menu: TaskMenu.sections(task, done: done, actions: actions)) {
                        actions.ticker.tick(id: task.id, title: task.title, done: !done)
                    } open: { actions.sheet = .task(task) }
                }
            }
            .padding(Spacing.x4)
            .glassEffect(.regular, in: .rect(cornerRadius: 24, style: .continuous))
            .padding(.horizontal, Spacing.x4)
            .padding(.top, Spacing.x4)
        }
    }
}
