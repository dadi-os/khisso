import SwiftUI
import UIKit

/// The one small moment when the last task is ticked: the filled check bounces once, as a system symbol effect. Still when
/// the list was already complete on arrival (the system holds symbol effects still under Reduce Motion).
struct Completion: View {
    let settled: Bool

    @State private var popped = false

    var body: some View {
        Image(systemName: "checkmark.circle.fill")
            .foregroundStyle(.tint)
            .symbolEffect(.bounce, value: popped)
            .onAppear { if !settled { popped = true } }
            .accessibilityHidden(true)
    }
}

/// One task of a list: a ring, its title (two lines at most) and ONE meta line that combines its facts ("Past due by
/// 12 days · IBIO 150"). The ring ticks it or takes the tick back; the rest of the row opens its sheet; a hold lifts the row
/// with its menu (TaskMenu, in a HoldCell).
struct ChecklistRow: View {
    let task: PlanTask
    let done: Bool
    let now: Date
    /// The hold menu's sections (TaskMenu).
    let menu: [[HoldItem]]
    let tick: () -> Void
    let open: () -> Void

    var body: some View {
        let shown = task.marked(done: done)
        let meta = TaskLogic.meta(shown, now: now)
        let urgent = TaskLogic.isUrgent(shown, now: now)
        HoldCell(menu: menu) {
            row(meta: meta, urgent: urgent)
        }
    }

    private func row(meta: String?, urgent: Bool) -> some View {
        HStack(alignment: .top, spacing: Spacing.x3) {
            Button(action: tick) {
                CheckCircle(done: done).frame(width: 36, height: 36)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(done ? "Take back \(task.title)" : "Check off \(task.title)")
            Button(action: open) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(task.title)
                        .font(.callout.weight(.medium))
                        .foregroundStyle(done ? Color.inkMuted : .ink)
                        .strikethrough(done, color: .inkFaint)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    if let meta, !done {
                        Text(meta)
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(urgent ? Color.lateInk : .inkMuted)
                            .lineLimit(1)
                    }
                }
                .padding(.vertical, Spacing.x1)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .topLeading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityValue(done ? "Checked" : "Not checked")
        }
        .padding(.leading, -Spacing.x1)
    }
}
