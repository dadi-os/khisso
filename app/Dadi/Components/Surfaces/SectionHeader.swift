import SwiftUI

/// SectionHeader is the one section role of every page: a title with its count or one short summary beside it in the
/// secondary ink, and an optional trailing control ("Idle 19" on Agents, "All items 83" on Chaavi, a Ghar scope, System's
/// "Modules All healthy", "Drives 2", "Errors 3" with Show all). The title is the `sectionTitle` role and the summary
/// `sectionCount`; it carries the section rhythm (16 pt above, 12 pt below) and stacks the control under the title at
/// accessibility sizes. `compact` is the same header one text style smaller with a tighter rhythm, for a card's title inside
/// a popover. Its leading edge is its container's: callers set it on the page's text edge.
struct SectionHeader<Trailing: View>: View {
    let title: String
    /// How many the section holds, or a short state ("2 of 5 on"); nil while unknown.
    var count: String?
    /// A chevron after the title, for a header that opens its section's own page.
    var chevron = false
    /// One text style smaller with a tighter rhythm, for a card's title inside a popover.
    var compact = false
    @ViewBuilder let trailing: () -> Trailing

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.x2)) : AnyLayout(HStackLayout(alignment: .center, spacing: Spacing.x2))
        layout {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.x2) {
                Text(title).font(compact ? .sectionTitleCompact : .sectionTitle).foregroundStyle(.primary)
                if chevron { Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.tertiary).accessibilityHidden(true) }
                if let count {
                    Text(count).font(compact ? .sectionCountCompact : .sectionCount).foregroundStyle(.secondary).monospacedDigit().contentTransition(.numericText())
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
            trailing()
        }
        .textCase(nil)
        .padding(.top, compact ? Spacing.x3 : Spacing.x4)
        .padding(.bottom, compact ? Spacing.x1 : Spacing.x3)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension SectionHeader where Trailing == EmptyView {
    /// A section header with no trailing control.
    init(title: String, count: String? = nil, chevron: Bool = false, compact: Bool = false) {
        self.init(title: title, count: count, chevron: chevron, compact: compact) { EmptyView() }
    }
}
