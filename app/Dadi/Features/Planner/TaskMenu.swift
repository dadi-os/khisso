import UIKit

/// TaskMenu is the hold menu every task row offers (the Tasks popover and Someday), for a HoldCell: Check off or Take back;
/// while an agent keeps an open task, a day to ask that agent for (Today, Tomorrow, the days after, or Pick a day, which
/// opens the task with its date picker) and, for a task that has a day, Send to Someday (the agent's chat with the words
/// ready); Message agent; Details; Copy title. The owner never writes a task's day himself: the agent that keeps it does.
enum TaskMenu {
    /// The menu's sections for `task`.
    /// - Parameters:
    ///   - done: ticked or not, as the row shows it.
    ///   - day: the day the task is listed on; nil in Someday.
    ///   - schedule: asks the task's agent for this day.
    ///   - open: opens the task's popover, with its date picker when true.
    @MainActor static func sections(_ task: PlanTask, done: Bool, on day: Date?, actions: PlannerActions, schedule: @escaping (Date) -> Void, open: @escaping (_ picking: Bool) -> Void) -> [[HoldItem]] {
        let kept = actions.agent(for: task.owner) != nil
        let now = actions.clock.now
        let calendar = actions.clock.calendar
        var move: [HoldItem] = []
        if kept, !done {
            var days = SomedayBoard.days(from: now, calendar: calendar)
                .filter { candidate in day.map { !calendar.isDate($0, inSameDayAs: candidate) } ?? true }
                .map { candidate -> HoldItem in
                    let words = SomedayBoard.tile(candidate, now: now, calendar: calendar)
                    let title = ["Today", "Tomorrow"].contains(words.name) ? words.name : "\(words.name), \(words.date)"
                    return HoldItem(title: title) { schedule(candidate) }
                }
            days.append(HoldItem(title: "Pick a day…", symbol: "calendar") { open(true) })
            move.append(HoldItem(title: day == nil ? "Schedule" : "Move to", symbol: "calendar.badge.clock", children: days))
            if day != nil { move.append(HoldItem(title: "Send to Someday", symbol: "tray") { actions.askSomeday(task) }) }
        }
        return [
            [HoldItem(title: done ? "Take back" : "Check off", symbol: done ? "arrow.uturn.backward" : "checkmark.circle") { actions.tick(task, done: !done) }],
            move,
            kept ? [HoldItem(title: "Message agent", symbol: "bubble.left") { actions.messageOwner(task.owner) }] : [],
            [
                HoldItem(title: "Details", symbol: "info.circle") { open(false) },
                HoldItem(title: "Copy title", symbol: "doc.on.doc") { UIPasteboard.general.string = task.title; Health.shared.say("Copied") },
            ],
        ]
    }
}
