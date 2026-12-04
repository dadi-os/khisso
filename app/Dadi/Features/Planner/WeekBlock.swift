import SwiftUI

/// One plan in a week column, a floating slab: a tone dot (a check once attended) and a 13 pt title wrapped at whole words
/// on the lines that fit, with its 12 pt time under it when the slab is single-lane, wide and tall enough. The plan on now
/// takes the sage wash and border, an ended plan the past slab, a declined one a dashed outline, a missed one a struck title.
struct WeekBlock: View {
    let plan: Plan
    let state: TimeState
    let width: CGFloat
    let height: CGFloat
    let lanes: Int
    let actions: PlannerActions

    private typealias M = WeekMetrics

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.openURL) private var openURL

    var body: some View {
        let narrow = lanes > 1 || width < 96
        let padX = narrow ? M.blockPadNarrow : M.blockPadWide
        let padY = height < M.timeLineMinHeight ? M.blockPadShort : M.blockPadY
        let timed = !narrow && height >= M.timeLineMinHeight
        let textWidth = width - 2 * padX - (narrow ? 0 : M.dot + M.dotGap)
        let lineHeight = 16 * TitleFit.lineScale(size: typeSize)
        let lines = TitleFit.lines(plan.title, width: textWidth, weight: .semibold, size: typeSize, maxLines: max(1, Int((height - 2 * padY - (timed ? lineHeight : 0)) / lineHeight)))
        let look = PlanCardLook(plan, state: state)
        let captioned = look.caption != nil && !narrow && height >= M.captionMinHeight
        HoldCell(action: { actions.sheet = .plan(plan) }, corner: Radius.chip, menu: PlanMenu.sections(plan, actions: actions, openURL: openURL)) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .top, spacing: M.dotGap) {
                    if look.check {
                        Image(systemName: "checkmark").font(.caption.weight(.bold)).foregroundStyle(Color.sageDeep).frame(height: 16)
                    } else if !narrow {
                        Circle().fill(plan.tone).frame(width: M.dot, height: M.dot).padding(.top, Spacing.x1)
                    }
                    Text(plan.title)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(plan.declined || state == .past || look.struck ? Color.inkMuted : .ink)
                        .strikethrough(look.struck)
                        .lineLimit(lines)
                        .truncationMode(.tail)
                        .multilineTextAlignment(.leading)
                }
                if timed, !narrow, meetingLink(plan) != nil {
                    Image(systemName: "video").font(.caption2.weight(.semibold)).foregroundStyle(.inkFaint).padding(.leading, M.dot + M.dotGap)
                }
                if captioned, let caption = look.caption {
                    Text(caption).font(.caption.weight(.semibold)).foregroundStyle(look.check ? Color.sageDeep : .inkMuted).lineLimit(1).padding(.leading, look.check ? Spacing.x5 : M.dot + M.dotGap)
                }
                if timed, let end = plan.endAt {
                    ViewThatFits(in: .horizontal) {
                        Text("\(Phrase.clock(plan.startAt)) – \(Phrase.clock(end))")
                        Text(Phrase.clock(plan.startAt))
                    }
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.inkMuted)
                    .lineLimit(1)
                    .padding(.leading, look.check ? Spacing.x5 : M.dot + M.dotGap)
                }
            }
            .padding(.horizontal, padX)
            .padding(.vertical, padY)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .frame(height: height)
            .planCardSurface(look, radius: M.blockRadius)
            .shadow(color: .black.opacity(look.opacity < 1 ? 0 : 0.06), radius: 1, y: 1)
            .contentShape(.rect)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(plan.title), \(planWhen(plan))")
        }
    }
}
