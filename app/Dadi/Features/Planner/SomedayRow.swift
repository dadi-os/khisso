import SwiftUI

/// One quiet Someday row: a ring that ticks the task, its title in up to three lines over its keeper and "Checked 3d ago", or,
/// once its keeper was asked for a day, "Asked health-specialist to schedule · Fri, Nov 27" breathing until the task gains a close.
/// Long-press and drag the row onto a day tile, or tap Schedule and then a tile. A loose plan is the same row without a ring.
struct SomedayRow: View {
    let title: String
    /// The quiet line: who keeps it and when it was last checked, or a plan's day and keeper.
    let meta: String
    /// The agent that keeps it, drawn as its avatar before the quiet line.
    var keeper: (name: String, icon: String)?
    /// The ask waiting on the task's agent, which replaces the quiet line.
    var asked: String?
    /// Ticked and about to collapse: the title is struck through.
    var struck = false
    /// Waiting for a day from the strip.
    var armed = false
    /// The task to carry when the row is dragged; nil for a plan.
    var dragging: String?
    /// Ticks the task; nil for a plan, which has a mark in the ring's place.
    var tick: (() -> Void)?
    /// Arms the row for a day from the strip; nil for a plan.
    var schedule: (() -> Void)?
    /// Opens the task's or plan's sheet.
    let open: () -> Void

    @State private var breathing = false

    var body: some View {
        HStack(spacing: Spacing.x1) {
            lead
            Button(action: open) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.callout)
                        .foregroundStyle(struck ? Color.inkMuted : .ink)
                        .strikethrough(struck)
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                    if let line = asked ?? (meta.isEmpty ? nil : meta) {
                        HStack(spacing: Spacing.x1) {
                            if asked == nil, let keeper { AgentTile(name: keeper.name, icon: keeper.icon, size: 16) }
                            Text(line)
                                .font(.caption)
                                .foregroundStyle(asked == nil ? Color.inkMuted : .sageText)
                                .fontWeight(asked == nil ? .regular : .medium)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            if let schedule {
                Button(action: schedule) {
                    Image(systemName: armed ? "calendar.badge.clock" : "calendar.badge.plus")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(armed ? Color.sageDeep : .inkMuted)
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Schedule")
                .accessibilityHint("Then pick a day below")
            }
        }
        .padding(.vertical, Spacing.x1)
        .frame(minHeight: 48)
        .background(Color.sage.opacity(armed ? 0.2 : 0), in: .rect(cornerRadius: Radius.chip, style: .continuous))
        .opacity(struck ? 0.55 : asked != nil ? (breathing ? 0.9 : 0.65) : 1)
        .ambient(Motion.breath, $breathing, while: asked != nil)
        .dadiAnimation(Motion.fast, value: armed)
        .modifier(DragSource(task: dragging, title: title))
    }

    @ViewBuilder
    private var lead: some View {
        if let tick {
            Button(action: tick) {
                CheckCircle(done: struck).frame(width: 44, height: 44).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .disabled(struck)
            .accessibilityLabel("Check off \(title)")
        } else {
            Image(systemName: "calendar")
                .font(.footnote)
                .foregroundStyle(.sageDeep)
                .frame(width: 44, height: 44)
                .accessibilityHidden(true)
        }
    }
}

/// Makes a task row draggable onto a day tile, and leaves a plan row alone.
private struct DragSource: ViewModifier {
    let task: String?
    let title: String

    func body(content: Content) -> some View {
        if let task {
            content.draggable(SomedayBoard.Drag(task: task)) {
                Text(title)
                    .font(.callout)
                    .lineLimit(1)
                    .padding(Spacing.x3)
                    .frame(maxWidth: 240)
                    .background(Color.boneRaised, in: .rect(cornerRadius: Radius.control, style: .continuous))
            }
        } else {
            content
        }
    }
}
