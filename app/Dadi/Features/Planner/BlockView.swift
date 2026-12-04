import SwiftUI
import UIKit

/// One plan on the grid as a card. Under 58 pt it is one line (title and time); taller it adds the plan's situation
/// ("Now · 12 min left", "Ended 8h ago · Attended") and then its place and room, its own clock when planned in
/// another zone, or "1 h 30 min long". The note is the sheet's. Past and declined plans are quiet, a declined one
/// dashed; the plan on now is sage-filled with a 2 pt hairline showing how much of it has gone.
struct BlockView: View {
    let segment: PlannerLayout.Segment
    let state: TimeState
    let now: Date
    let height: CGFloat
    let width: CGFloat
    let actions: PlannerActions

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.landscape) private var landscape
    @Environment(\.openURL) private var openURL

    var body: some View {
        let plan = segment.block
        let look = PlanCardLook(plan, state: state)
        let compact = height < 58
        let narrow = segment.lanes > 1 || width < 120
        HoldCell(action: { actions.sheet = .plan(plan) }, corner: Radius.chip, menu: PlanMenu.sections(plan, actions: actions, openURL: openURL)) {
            VStack(alignment: .leading, spacing: 2) {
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
                        .lineLimit(TitleFit.lines(plan.title, width: width - 20 - 15, weight: .semibold, size: typeSize, maxLines: narrow ? max(1, Int((height - 8) / (17 * TitleFit.lineScale(size: typeSize)))) : compact ? 1 : 2))
                        .multilineTextAlignment(.leading)
                    if meetingLink(plan) != nil { Image(systemName: "video").font(.caption2.weight(.semibold)).foregroundStyle(.inkFaint) }
                    Spacer(minLength: 0)
                    if !narrow, let end = plan.endAt, compact || height < 76 {
                        ViewThatFits(in: .horizontal) {
                            Text("\(Phrase.clock(plan.startAt)) – \(Phrase.clock(end))")
                            Text(Phrase.clock(plan.startAt))
                        }
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.inkMuted)
                        .lineLimit(1)
                    }
                }
                if !compact && !narrow {
                    // The Now card above the Day already says "Now · time left" for the plan on now.
                    if state != .now || landscape || look.caption != nil { Text(situation(plan)).font(.caption.weight(look.check ? .semibold : .regular)).foregroundStyle(look.check || state == .now ? Color.sageDeep : .inkMuted).lineLimit(1).padding(.leading, Spacing.x3) }
                    if let third = thirdLine(plan), height >= 78 {
                        Text(third).font(.caption).foregroundStyle(.inkMuted).lineLimit(1).padding(.leading, Spacing.x3)
                    }
                }
            }
            .padding(.horizontal, Spacing.x2)
            .padding(.vertical, compact ? 0 : Spacing.x2)
            .frame(height: height, alignment: compact ? .leading : .topLeading)
            .overlay(alignment: .bottom) { if state == .now && !look.check { progress(plan) } }
            .clipShape(.rect(cornerRadius: Radius.chip, style: .continuous))
            .planCardSurface(look, radius: 12)
            .contentShape(.rect)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(plan.title), \(planWhen(plan)), \(PlanTime.situation(plan, now: now, state: state))")
        }
    }

    /// The situation line: Ankur's answer first when he gave one ("Attended · Ended 8h ago"), else the plan's own.
    private func situation(_ plan: Plan) -> String {
        guard let caption = PlanCardLook(plan, state: state).caption else { return PlanTime.situation(plan, now: now, state: state) }
        return "\(caption) · \(PlanTime.status(plan, now: now, state: state))"
    }

    private func progress(_ plan: Plan) -> some View {
        let total = (plan.endAt ?? plan.startAt).timeIntervalSince(plan.startAt)
        let fraction = total > 0 ? min(1, max(0, now.timeIntervalSince(plan.startAt) / total)) : 0
        return GeometryReader { proxy in
            Rectangle().fill(Color.sageDeep).frame(width: proxy.size.width * fraction)
        }
        .frame(height: 2)
    }

    private func thirdLine(_ plan: Plan) -> String? {
        if let place = plan.place { return place.room.map { "\(place.title) · room \($0)" } ?? place.title }
        if let own = PlanZone.plannedClock(plan) { return own }
        return plan.endAt.map { "\(Phrase.duration($0.timeIntervalSince(plan.startAt))) long" }
    }
}
