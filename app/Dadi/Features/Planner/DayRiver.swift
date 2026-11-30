import SwiftUI

/// The Day as a river of plans in time order, for accessibility text sizes where the hour grid's lanes and 64 pt hour column
/// cannot hold a word: each plan a full-width card with its time over its title, the free time between plans as a line, and
/// today's Now as a marker where it falls. Custom because Apple has no day agenda for plans with free time between them.
struct DayRiver: View {
    let segments: [PlannerLayout.Segment]
    let plans: [Plan]
    let today: Bool
    let now: Date
    let actions: PlannerActions

    var body: some View {
        let nextID = today ? PlanTime.nextPlanID(PlanFilter.grid(plans), now: now) : nil
        let nowMinute = PlannerLayout.minute(of: now)
        let gaps = PlannerLayout.gaps(segments)
        VStack(alignment: .leading, spacing: Spacing.x2) {
            ForEach(Array(segments.enumerated()), id: \.element.id) { index, segment in
                if today, segment.startMin > nowMinute, index == 0 || segments[index - 1].endMin <= nowMinute { marker }
                card(segment, state: PlanTime.state(segment.block, now: now, nextID: nextID)).id(segment.id)
                if index + 1 < segments.count, let gap = gaps.first(where: { $0.startMin >= segment.drawnEndMin && $0.endMin <= segments[index + 1].startMin }) {
                    Label("Free · \(Phrase.duration(TimeInterval(gap.endMin - gap.startMin) * 60))", systemImage: "ellipsis")
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(.inkMuted)
                        .padding(.leading, Spacing.x3)
                }
            }
            if today, segments.last.map({ $0.endMin <= nowMinute }) ?? true { marker }
        }
        .scrollTargetLayout()
        .padding(.horizontal, Spacing.x5)
        .padding(.top, Spacing.x2)
    }

    private var marker: some View {
        Label("Now · \(Phrase.clock(now))", systemImage: "arrowtriangle.right.fill")
            .font(.footnote.weight(.bold))
            .foregroundStyle(.sageDeep)
    }

    private func card(_ segment: PlannerLayout.Segment, state: TimeState) -> some View {
        let plan = segment.block
        let look = PlanCardLook(plan, state: state)
        return Button { actions.sheet = .plan(plan) } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(plan.endAt.map { "\(Phrase.clock(plan.startAt)) – \(Phrase.clock($0))" } ?? Phrase.clock(plan.startAt)).font(.caption.monospacedDigit()).foregroundStyle(.inkMuted)
                Text(plan.title).font(.headline).foregroundStyle(plan.declined || look.struck ? Color.inkMuted : .ink).strikethrough(look.struck).multilineTextAlignment(.leading)
                Text(PlanTime.situation(plan, now: now, state: state)).font(.caption).foregroundStyle(state == .now ? Color.sageDeep : .inkMuted)
            }
            .padding(Spacing.x3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .planCardSurface(look, radius: 16)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .contentShape(.contextMenuPreview, .rect(cornerRadius: 16, style: .continuous))
        .contextMenu { PlanMenu(plan: plan, actions: actions) }
    }
}
