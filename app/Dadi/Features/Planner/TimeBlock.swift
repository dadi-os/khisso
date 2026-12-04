import SwiftUI

/// TimeBlock is one plan on the timeline: its tone dot (a check once attended), its title, and when it is tall enough its
/// time range. Nothing else is written on it; the rest is its popover's. How it stands is its look: upcoming, on now (accent
/// border and fill), past (quiet), attended (sage), not attended (dashed, struck), declined (dashed, muted). A tap opens the
/// plan; a hold lifts the block with its menu.
struct TimeBlock: View {
    let plan: Plan
    let state: TimeState
    let height: CGFloat
    /// The block shares its row with another, so it has no room for a second line.
    let narrow: Bool
    let actions: PlannerActions

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.openURL) private var openURL

    var body: some View {
        let look = PlanCardLook(plan, state: state)
        let line = 17 * TitleFit.lineScale(size: typeSize)
        let timed = !narrow && height >= line * 2 + 14
        let short = height < line + 16
        let titleLines = max(1, Int((height - 10 - (timed ? line : 0)) / line))
        HoldCell(action: { actions.sheet = .plan(plan) }, corner: Radius.chip, menu: PlanMenu.sections(plan, actions: actions, openURL: openURL) { actions.sheet = .plan($0) }) {
            VStack(alignment: .leading, spacing: 1) {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.x2) {
                    if look.check {
                        Image(systemName: "checkmark").font(.caption2.weight(.bold)).foregroundStyle(Color.sageDeep).frame(width: 7)
                    } else {
                        Circle().fill(plan.tone).frame(width: 7, height: 7).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 1 }
                    }
                    Text(plan.title)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(plan.declined || look.struck ? Color.inkMuted : .ink)
                        .strikethrough(look.struck)
                        .lineLimit(min(titleLines, narrow ? 3 : 2))
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    if meetingLink(plan) != nil { Image(systemName: "video").font(.caption2.weight(.semibold)).foregroundStyle(.inkFaint) }
                }
                if timed, let end = plan.endAt {
                    Text("\(Phrase.clock(plan.startAt)) – \(Phrase.clock(end))")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.inkMuted)
                        .lineLimit(1)
                        .padding(.leading, Spacing.x4)
                }
            }
            .padding(.horizontal, Spacing.x2)
            .padding(.vertical, short ? 0 : Spacing.x2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: height, alignment: short ? .leading : .topLeading)
            .planCardSurface(look, radius: Radius.chip)
            .clipShape(.rect(cornerRadius: Radius.chip, style: .continuous))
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
