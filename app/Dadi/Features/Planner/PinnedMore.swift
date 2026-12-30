import SwiftUI

/// PinnedMore is the small popover behind the pinned strip's `+N`: the all-day plans that did not fit, as rows (the title, the
/// span of one that runs several days, and the owner's answer as a chip in the plan card's look). A row opens the plan; a hold lifts it with the plan's menu.
struct PinnedMore: View {
    let model: PlannerModel

    @Environment(\.openURL) private var openURL
    /// The plan opened over the list.
    @State private var detail: PlannerDetail?

    var body: some View {
        let day = model.shown
        let actions = model.actions
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.x3) {
                PopoverHeader(symbol: "calendar", title: "All day")
                PopoverCard(flush: true) {
                    ForEach(day.folded) { plan in
                        HoldCell(action: { detail = .plan(plan) }, corner: Radius.control, menu: PlanMenu.sections(plan, actions: actions, openURL: openURL) { detail = .plan($0) }) {
                            row(plan)
                        }
                        if plan.id != day.folded.last?.id { Hairline().padding(.leading, Spacing.x4) }
                    }
                }
            }
            .padding(.horizontal, Spacing.x5)
            .padding(.vertical, Spacing.x6)
            .popoverContent()
        }
        .scrollBounceBehavior(.basedOnSize)
        .plannerDetail($detail, actions: actions)
        .popoverPresentation()
    }

    /// The dot before a row's title, across.
    private static let dot: CGFloat = 7

    private func row(_ plan: Plan) -> some View {
        let look = PlanCardLook(PlanCardState.of(plan))
        return HStack(spacing: Spacing.x3) {
            if look.check {
                Image(systemName: "checkmark").font(.caption2.weight(.bold)).foregroundStyle(Color.sageDeep)
            } else {
                Circle().fill(plan.tone).frame(width: Self.dot, height: Self.dot)
            }
            Text(plan.title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(look.muted ? Color.inkMuted : .ink)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            Spacer(minLength: Spacing.x2)
            if let span = PlanFilter.spanRange(plan) {
                Text(span).font(.footnote.monospacedDigit()).foregroundStyle(.inkMuted).lineLimit(1)
            }
            if let caption = look.caption {
                Text(caption)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(look.muted ? Color.inkMuted : .ink)
                    .lineLimit(1)
                    .padding(.horizontal, Spacing.x2)
                    .frame(minHeight: 24)
                    .planCardSurface(look, radius: Radius.chip)
            }
        }
        .padding(.horizontal, Spacing.x4)
        .frame(minHeight: 48)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}
