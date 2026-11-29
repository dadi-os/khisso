import SwiftUI
import UIKit

/// The one small moment when the last task is ticked: a check that pops once with a ring that fades outward.
/// Still when the list was already complete on arrival or under Reduce Motion.
struct Completion: View {
    let settled: Bool

    @State private var popped = false
    @ReducedMotion private var reduceMotion

    var body: some View {
        let still = settled || reduceMotion
        ZStack {
            if !still {
                Circle()
                    .strokeBorder(Color.sage, lineWidth: 2)
                    .scaleEffect(popped ? 1.9 : 1)
                    .opacity(popped ? 0 : 0.5)
            }
            Circle()
                .fill(Color.sageDeep)
                .overlay { CheckStroke().stroke(Color.bone, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)).padding(Spacing.x1) }
                .scaleEffect(still || popped ? 1 : 0.5)
        }
        .frame(width: 22, height: 22)
        .onAppear {
            guard !still else { return }
            withAnimation(.spring(duration: 0.32, bounce: 0.45)) { popped = true }
        }
        .accessibilityHidden(true)
    }
}

/// One task of a list: a ring, its title (two lines at most) and ONE meta line that combines its facts ("Past due by
/// 12 days · IBIO 150"). The ring ticks it or takes the tick back; the rest of the row opens its sheet.
struct ChecklistRow: View {
    let task: PlanTask
    let done: Bool
    let now: Date
    let tick: () -> Void
    let open: () -> Void

    var body: some View {
        let shown = task.marked(done: done)
        let meta = TaskLogic.meta(shown, now: now)
        let urgent = TaskLogic.isUrgent(shown, now: now)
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
