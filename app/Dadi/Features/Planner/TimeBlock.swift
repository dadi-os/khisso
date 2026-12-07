import SwiftUI

/// TimeBlock is one plan on the timeline, an abstract block of time: a bar in the plan's tone down its leading edge (a check
/// beside the title once attended), its title, and when it is tall enough its time range. What it writes follows its height,
/// so it reads at every scale: a short block is a bar and one small line, a taller one a title of as many lines as fit, the
/// tallest its time range too. How it stands is its look: upcoming, on now (accent border and fill), past (quiet), attended
/// (sage), not attended (dashed, struck), declined (dashed, muted). A tap opens the plan; a hold lifts the block with its menu.
struct TimeBlock: View {
    let plan: Plan
    let state: TimeState
    let height: CGFloat
    /// The block shares its row with another, so it has no room for its time range.
    let narrow: Bool
    let actions: PlannerActions

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.openURL) private var openURL

    var body: some View {
        let look = PlanCardLook(plan, state: state)
        let scale = TitleFit.lineScale(size: typeSize)
        let small = height < 30 * scale
        let line = (small ? 14 : 17) * scale
        let timed = !narrow && height >= 17 * scale * 2 + 12
        let titleLines = max(1, Int((height - 6 - (timed ? line : 0)) / line))
        let corner = min(Radius.chip, height / 3)
        HoldCell(action: { actions.sheet = .plan(plan) }, corner: corner, menu: PlanMenu.sections(plan, actions: actions, openURL: openURL) { actions.sheet = .plan($0) }) {
            HStack(alignment: .top, spacing: Spacing.x2) {
                Capsule().fill(plan.declined ? Color.inkFaint : plan.tone).frame(width: 3).padding(.vertical, 3)
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.x1) {
                        if look.check { Image(systemName: "checkmark").font(.caption2.weight(.bold)).foregroundStyle(Color.sageDeep) }
                        Text(plan.title)
                            .font(small ? .caption.weight(.semibold) : .footnote.weight(.semibold))
                            .foregroundStyle(plan.declined || look.struck ? Color.inkMuted : .ink)
                            .strikethrough(look.struck)
                            .lineLimit(min(titleLines, 3))
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                        if !small, meetingLink(plan) != nil { Image(systemName: "video").font(.caption2.weight(.semibold)).foregroundStyle(.inkFaint) }
                    }
                    if timed, let end = plan.endAt {
                        Text("\(Phrase.clock(plan.startAt)) – \(Phrase.clock(end))")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.inkMuted)
                            .lineLimit(1)
                    }
                }
                .padding(.vertical, small ? 0 : 3)
                .frame(maxHeight: .infinity, alignment: small ? .leading : .topLeading)
            }
            .padding(.leading, 3)
            .padding(.trailing, Spacing.x2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: height)
            .planCardSurface(look, radius: corner)
            .clipShape(.rect(cornerRadius: corner, style: .continuous))
            .contentShape(.rect)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spoken)
        }
    }

    /// "Study block, 12:35 PM to 2:05 PM, Now · 12 min left".
    private var spoken: String {
        let range = plan.endAt.map { "\(Phrase.clock(plan.startAt)) to \(Phrase.clock($0))" } ?? Phrase.clock(plan.startAt)
        return "\(plan.title), \(range), \(plan.declined ? "Declined" : PlanTime.situation(plan, now: actions.clock.now, state: state))"
    }
}
