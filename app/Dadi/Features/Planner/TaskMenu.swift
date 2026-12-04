import UIKit

/// TaskMenu is the hold menu every task offers, in the Checklist, the Day's Due card and Month, for a HoldCell: Check off or
/// Take back, Message agent while an agent owns it, and Copy title.
enum TaskMenu {
    /// The menu's sections for `task`, ticked or not as `done` says.
    @MainActor static func sections(_ task: PlanTask, done: Bool, actions: PlannerActions) -> [[HoldItem]] {
        [
            [HoldItem(title: done ? "Take back" : "Check off", symbol: done ? "arrow.uturn.backward" : "checkmark.circle") { actions.ticker.tick(id: task.id, title: task.title, done: !done) }],
            actions.agent(for: task.owner) != nil ? [HoldItem(title: "Message agent", symbol: "bubble.left") { actions.messageOwner(task.owner) }] : [],
            [HoldItem(title: "Copy title", symbol: "doc.on.doc") { UIPasteboard.general.string = task.title }],
        ]
    }
}
