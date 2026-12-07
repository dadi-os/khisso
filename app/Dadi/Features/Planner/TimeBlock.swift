import SwiftUI

/// TimeBlock is one plan on the timeline, drawn as Thaali draws its plan cards: a clean raised slab with a hairline rim
/// and the faintest shadow; a round dot in the plan's tone before the title (the accent while it is on, faint once it has
/// ended); the time range trailing on the title's line; a check once attended and a dashed ring on a past plan nobody has
/// answered; and, when it is tall enough, one line under the title for where it stands ("Now · 12 min left", "Attended").
/// The plan that is on carries the accent rim, a sage wash and a 2 pt line along its foot that fills as it passes. Past is
/// quiet and flat, attended sage, not attended dashed and struck, declined dashed and muted. What it writes follows its
/// height, so it reads at every scale: a short block is the title's line alone, centred. A tap opens the plan; a hold lifts
/// the block with its menu.
struct TimeBlock: View {
    let plan: Plan
    let state: TimeState
    let height: CGFloat
    /// The block shares its row with another, so it has no room for its time range.
    let narrow: Bool
    let actions: PlannerActions

    /// The tone dot before the title, across.
    private static let dot: CGFloat = 7

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.openURL) private var openURL

    var body: some View {
        let look = PlanCardLook(plan, state: state)
        let scale = TitleFit.lineScale(size: typeSize)
        let small = height < 30 * scale
        let line = (small ? 14 : 17) * scale
        let detailed = !narrow && height >= 17 * scale * 2 + 12
        let titleLines = narrow ? max(1, Int((height - 6) / line)) : 1
        let corner = min(Radius.chip, height / 3)
        let quiet = (plan.declined || look.struck || state == .past) && plan.attended != true
        let raised = look.fill == .slab || look.fill == .now
        HoldCell(action: { actions.sheet = .plan(plan) }, corner: corner, menu: PlanMenu.sections(plan, actions: actions, openURL: openURL) { actions.sheet = .plan($0) }) {
            VStack(alignment: .leading, spacing: 1) {
                HStack(alignment: narrow ? .top : .center, spacing: Spacing.x2) {
                    if !narrow {
                        Circle().fill(state == .now ? Color.sageDeep : state == .past || plan.declined ? .inkFaint : plan.tone).frame(width: Self.dot, height: Self.dot)
                    }
                    Text(plan.title)
                        .font((small || narrow ? Font.caption : .footnote).weight(state == .now ? .bold : .semibold))
                        .foregroundStyle(quiet ? Color.inkMuted : .ink)
                        .strikethrough(look.struck)
                        .lineLimit(min(titleLines, 3))
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if !narrow, meetingLink(plan) != nil { Image(systemName: "video").font(.caption2.weight(.semibold)).foregroundStyle(.inkMuted) }
                    if !narrow, !small, let end = plan.endAt {
                        Text("\(Phrase.clock(plan.startAt)) – \(Phrase.clock(end))")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.inkMuted)
                            .lineLimit(1)
                            .layoutPriority(1)
                    }
                    if !narrow { mark(look) }
                }
                if detailed, let words = standing(look) {
                    Text(words)
                        .font(.caption)
                        .foregroundStyle(state == .now || state == .next ? Color.sageText : .inkMuted)
                        .lineLimit(1)
                        .padding(.leading, Self.dot + Spacing.x2)
                }
            }
            .padding(.horizontal, narrow ? Spacing.x1 + 2 : Spacing.x3)
            .padding(.vertical, small || !detailed && !narrow ? 0 : Spacing.x1 + 2)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: detailed || narrow ? .topLeading : .leading)
            .frame(height: height)
            .overlay(alignment: .bottomLeading) { if state == .now, !plan.declined { progress } }
            .planCardSurface(look, radius: corner)
            .clipShape(.rect(cornerRadius: corner, style: .continuous))
            .shadow(color: .black.opacity(raised ? 0.06 : 0), radius: 1, y: 1)
            .contentShape(.rect)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spoken)
        }
    }

    /// A check once attended; a dashed ring on a past plan nobody has answered.
    @ViewBuilder
    private func mark(_ look: PlanCardLook) -> some View {
        if look.check {
            Image(systemName: "checkmark").font(.caption2.weight(.bold)).foregroundStyle(Color.sageDeep)
        } else if state == .past, !plan.declined, plan.attended == nil {
            Circle().strokeBorder(Color.inkFaint, style: StrokeStyle(lineWidth: 1.5, dash: [3, 2])).frame(width: 11, height: 11)
        }
    }

    /// Where the plan stands, for the line under the title: the clock's phrase while it is on or next, and Ankur's answer.
    private func standing(_ look: PlanCardLook) -> String? {
        let phase = state == .later || plan.declined ? nil : PlanTime.status(plan, now: actions.clock.now, state: state)
        let words = [phase, look.caption ?? (plan.declined ? "Declined" : nil)].compactMap { $0 }
        return words.isEmpty ? nil : words.joined(separator: " · ")
    }

    /// The line along the foot of the plan that is on, as wide as the share of it that has passed.
    private var progress: some View {
        let total = plan.endAt.map { $0.timeIntervalSince(plan.startAt) } ?? 0
        let passed = total > 0 ? min(1, max(0, actions.clock.now.timeIntervalSince(plan.startAt) / total)) : 0
        return GeometryReader { box in
            Rectangle().fill(Color.sageDeep).frame(width: box.size.width * passed, height: 2).frame(maxHeight: .infinity, alignment: .bottom)
        }
        .accessibilityHidden(true)
    }

    /// "Study block, 12:35 PM to 2:05 PM, Now · 12 min left".
    private var spoken: String {
        let range = plan.endAt.map { "\(Phrase.clock(plan.startAt)) to \(Phrase.clock($0))" } ?? Phrase.clock(plan.startAt)
        return "\(plan.title), \(range), \(plan.declined ? "Declined" : PlanTime.situation(plan, now: actions.clock.now, state: state))"
    }
}
