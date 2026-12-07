import SwiftUI

/// PinnedStrip is what stays above the hours: the day's all-day plans (and plans covering the whole day) as chips, two at
/// most, then `+N` opening the rest in a small popover. A chip opens its plan; a hold lifts it with the plan's menu.
struct PinnedStrip: View {
    let day: PlannerDay
    let actions: PlannerActions

    @Environment(\.openURL) private var openURL

    var body: some View {
        HStack(spacing: Spacing.x2) {
            ForEach(day.chips) { plan in
                HoldCell(action: { actions.sheet = .plan(plan) }, corner: Radius.chip, menu: PlanMenu.sections(plan, actions: actions, openURL: openURL) { actions.sheet = .plan($0) }) {
                    PinnedChip(plan: plan, state: day.state(of: plan))
                }
            }
            if !day.folded.isEmpty {
                Button { actions.sheet = .more } label: {
                    Text("+\(day.folded.count)")
                        .font(.footnote.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.ink)
                        .padding(.horizontal, Spacing.x3)
                        .frame(minHeight: 36)
                        .glassEffect(.regular, in: .rect(cornerRadius: Radius.chip, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(day.folded.count) more all-day plans")
            }
        }
        .padding(.horizontal, Spacing.x4)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("All day")
    }
}

/// PinnedPager is the all-day strip as it moves with a sideways swipe of the timeline: the strip of the day leaving and
/// the strip of the day coming in, side by side, following the finger with the day's page. At rest it is the shown day's
/// strip. The strips are built when the days change; only their offset follows the pager frame by frame (PinnedSlide).
struct PinnedPager: View {
    let model: PlannerModel
    let pager: DayPagerTrack

    var body: some View {
        let leading = pager.leading ?? model.day
        PinnedSlide(pager: pager, leading: strip(leading), trailing: pager.trailing.map { strip($0) })
    }

    @ViewBuilder
    private func strip(_ date: Date) -> some View {
        let day = model.snapshot(of: date)
        if !day.pinned.isEmpty {
            PinnedStrip(day: day, actions: model.actions).padding(.top, Spacing.x2).frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// Two all-day strips side by side, set where the day pager is: the one piece of the strip that is redrawn as a swipe moves.
private struct PinnedSlide<Leading: View, Trailing: View>: View {
    let pager: DayPagerTrack
    let leading: Leading
    let trailing: Trailing?

    var body: some View {
        let fraction = pager.fraction
        ZStack(alignment: .topLeading) {
            leading
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .visualEffect { content, proxy in content.offset(x: -fraction * proxy.size.width) }
            if fraction > 0, let trailing {
                trailing
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                    .visualEffect { content, proxy in content.offset(x: (1 - fraction) * proxy.size.width) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .clipped()
    }
}

/// One pinned plan: its tone dot (a check once attended) and its title on one line, in the plan's look.
struct PinnedChip: View {
    let plan: Plan
    let state: TimeState

    var body: some View {
        let look = PlanCardLook(plan, state: plan.allDay && plan.attended == nil && !plan.declined ? .later : state)
        HStack(spacing: Spacing.x2) {
            if look.check {
                Image(systemName: "checkmark").font(.caption2.weight(.bold)).foregroundStyle(Color.sageDeep)
            } else {
                Circle().fill(plan.tone).frame(width: 7, height: 7)
            }
            Text(plan.title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(plan.declined || look.struck ? Color.inkMuted : .ink)
                .strikethrough(look.struck)
                .lineLimit(1)
        }
        .padding(.horizontal, Spacing.x3)
        .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
        .planCardSurface(look, radius: Radius.chip)
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(plan.title), \(PlanFilter.spanRange(plan) ?? "all day")\(plan.declined ? ", declined" : "")")
    }
}
