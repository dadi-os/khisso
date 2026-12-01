import SwiftUI

/// The agent's helper tasks, a row each as on System; tapping one opens its card, where it is paused, resumed or stopped.
/// As Thaali's popover lists them: only the active ones while any is active, else the idle ones; never the asleep or stopped
/// ones, and no toggle to show them.
struct HelperTasks: View {
    /// The owning agent's name.
    let owner: String
    /// The agent's helper tasks, most recently active first.
    let tasks: [NasTask]
    /// Reads the tasks again, after one was stopped or changed.
    let changed: () async -> Void

    /// The tasks the card lists from `tasks`: the working, paused or asking ones while any is, else the idle ones.
    static func shown(_ tasks: [NasTask]) -> [NasTask] {
        let active = tasks.filter { ["working", "paused", "asking"].contains($0.status) }
        return active.isEmpty ? tasks.filter { $0.status == "idle" } : active
    }

    var body: some View {
        let shown = Self.shown(tasks)
        let active = shown.filter { $0.status != "idle" }.count
        AgentSection(title: "Helper tasks", count: active > 0 ? "\(active) active" : "\(shown.count) idle") {
            VStack(spacing: 0) {
                ForEach(shown) { task in
                    TaskRow(task: task, owner: owner, changed: changed).padding(.vertical, Spacing.x2)
                    if task.id != shown.last?.id { Hairline() }
                }
            }
        }
    }
}
