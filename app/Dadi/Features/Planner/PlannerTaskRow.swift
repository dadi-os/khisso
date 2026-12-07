import SwiftUI

/// PlannerTaskRow is the one row of the Planner's lists (the Tasks popover and Someday): a ring that ticks a task (a loose
/// plan has a calendar mark in its place), the title, and one quiet line under it (what is due and where, or who keeps it and
/// when it was last checked; in the late ink when it is urgent), which an ask waiting on its agent replaces ("Asked
/// health-specialist to schedule · Fri, Nov 27", breathing). The ring ticks; the rest of the row opens its popover; a hold
/// lifts the whole row with its menu.
struct PlannerTaskRow: View {
    let title: String
    /// The quiet line; nil for none.
    var meta: String?
    /// The quiet line reads in the late ink.
    var urgent = false
    /// The icon of the agent that keeps it, drawn before the quiet line.
    var keeper: String?
    /// The ask waiting on the task's agent, which replaces the quiet line.
    var asked: String?
    /// Ticked: the title is struck through.
    var done = false
    /// The hold menu's sections.
    let menu: [[HoldItem]]
    /// Ticks the task or takes the tick back; nil for a plan.
    var tick: (() -> Void)?
    /// Opens the task's or plan's popover.
    let open: () -> Void

    @State private var breathing = false

    var body: some View {
        HoldCell(corner: Radius.control, menu: menu) {
            HStack(alignment: .center, spacing: Spacing.x1) {
                lead
                Button(action: open) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.callout.weight(.medium))
                            .foregroundStyle(done ? Color.inkMuted : .ink)
                            .strikethrough(done, color: .inkFaint)
                            .lineLimit(3)
                            .multilineTextAlignment(.leading)
                        if let line = asked ?? meta, !line.isEmpty, !done {
                            HStack(spacing: Spacing.x1) {
                                if asked == nil, let keeper { AgentTile(icon: keeper, size: 16) }
                                Text(line)
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(asked != nil ? Color.sageText : urgent ? .lateInk : .inkMuted)
                                    .fontWeight(asked == nil ? .regular : .medium)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                            }
                        }
                    }
                    .padding(.vertical, Spacing.x2)
                    .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityValue(tick == nil ? "" : done ? "Checked" : "Not checked")
            }
            .padding(.leading, Spacing.x1)
            .padding(.trailing, Spacing.x4)
            .opacity(asked != nil && !done ? (breathing ? 0.95 : 0.7) : 1)
            .ambient(Motion.breath, $breathing, while: asked != nil && !done)
        }
    }

    @ViewBuilder
    private var lead: some View {
        if let tick {
            Button(action: tick) {
                CheckCircle(done: done).frame(width: 44, height: 44).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(done ? "Take back \(title)" : "Check off \(title)")
        } else {
            Image(systemName: "calendar")
                .font(.footnote)
                .foregroundStyle(.sageDeep)
                .frame(width: 44, height: 44)
                .accessibilityHidden(true)
        }
    }
}

extension View {
    /// Styles this list as a Planner popover's: inset cards over the popover's field, sized by their rows.
    func plannerList() -> some View {
        listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .environment(\.defaultMinListRowHeight, 1)
            .listSectionSpacing(.compact)
    }

    /// Styles this as a row of a Planner popover's list: edge to edge on the card PopoverCard draws, so a held row lifts whole.
    func plannerRow() -> some View {
        listRowInsets(EdgeInsets())
            .listRowBackground(Rectangle().fill(.thinMaterial))
            .listRowSeparatorTint(.rule)
            .alignmentGuide(.listRowSeparatorLeading) { _ in Spacing.x4 }
    }

    /// Styles this as something said in a Planner popover's list that is not a row of a card (a banner, an empty state).
    func plannerNote() -> some View {
        listRowInsets(EdgeInsets(top: 0, leading: Spacing.x1, bottom: 0, trailing: Spacing.x1))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }

    /// The swipes of a task row: right ticks it or takes the tick back, left messages the agent that keeps it.
    func taskSwipes(_ task: PlanTask, done: Bool, actions: PlannerActions, tick: @escaping () -> Void) -> some View {
        swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button(action: tick) { Label(done ? "Take back" : "Check off", systemImage: done ? "arrow.uturn.backward" : "checkmark") }
                .tint(.sageDeep)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if actions.agent(for: task.owner) != nil {
                Button { actions.messageOwner(task.owner) } label: { Label("Message agent", systemImage: "bubble.left") }
                    .tint(.tide)
            }
        }
    }
}
