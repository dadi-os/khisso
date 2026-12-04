import SwiftUI

/// PinnedMore is the small popover behind the pinned strip's `+N`: the all-day plans that did not fit, as rows (the title, and
/// the span of one that runs several days). A row opens the plan; a hold lifts it with the plan's menu.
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

    private func row(_ plan: Plan) -> some View {
        HStack(spacing: Spacing.x3) {
            Circle().fill(plan.tone).frame(width: 7, height: 7)
            Text(plan.title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(plan.declined ? Color.inkMuted : .ink)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            Spacer(minLength: Spacing.x2)
            if let span = PlanFilter.spanRange(plan) {
                Text(span).font(.footnote.monospacedDigit()).foregroundStyle(.inkMuted).lineLimit(1)
            }
        }
        .padding(.horizontal, Spacing.x4)
        .frame(minHeight: 48)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}
