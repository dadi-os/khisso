import SwiftUI

/// GharScopeHeader names what the page shows (Everywhere or a tag, whose name opens the tag page) with how many of its lights
/// are on beside it, and one glass power button that switches all of them, in their light while any is lit.
struct GharScopeHeader: View {
    let title: String
    let summary: GharSummary
    /// The tag being shown; nil for Everywhere.
    var tag: GharDevice.Tag?
    /// The zoom transition's namespace, shared with the tag page.
    var zoom: Namespace.ID?
    /// Opens the tag page.
    let openTag: (GharDevice.Tag) -> Void
    /// Switches every light shown.
    let power: (Bool) -> Void

    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var dynamicType

    /// The power button's symbol in the lit lights' colour, darkened on the light ground so a pale white still reads.
    private var powerInk: Color {
        let light = summary.color ?? .white(kelvin: 2700)
        return scheme == .dark ? light.color : light.mixed(with: .black, by: 0.45).color
    }

    var body: some View {
        let lit = summary.on > 0
        HStack(spacing: Spacing.x3) {
            if let tag {
                Button { openTag(tag) } label: { heading(chevron: true) }
                    .buttonStyle(.plain)
                    .modifier(ZoomSource(id: tag.id, zoom: zoom))
                    .accessibilityHint("Opens the tag")
            } else {
                heading(chevron: false)
            }
            Spacer(minLength: 0)
            if summary.total > 0 {
                Button { power(!lit) } label: { Image(systemName: "power").frame(width: Spacing.x6, height: Spacing.x6) }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                    .foregroundStyle(lit ? powerInk : Color.primary)
                    .accessibilityLabel(lit ? "Switch \(title) off" : "Switch \(title) on")
            }
        }
    }

    private func heading(chevron: Bool) -> some View {
        let layout = dynamicType.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.x2))
        return layout {
            Text(title).font(.title2.weight(.bold)).foregroundStyle(Color.primary)
            if chevron { Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.tertiary) }
            if summary.total > 0 {
                Text(GharLayout.status(summary)).font(.subheadline).foregroundStyle(.secondary).contentTransition(.numericText())
            }
        }
        .contentShape(.rect)
    }
}

/// Marks a view as the source of the tag page's zoom transition when a namespace is given.
private struct ZoomSource: ViewModifier {
    let id: String
    let zoom: Namespace.ID?

    func body(content: Content) -> some View {
        if let zoom { content.matchedTransitionSource(id: id, in: zoom) } else { content }
    }
}

/// GharScenes is All off and Evening as two glass buttons, one tap each: the scenes he reaches for most.
struct GharScenes: View {
    let store: GharStore
    /// Fills the row's width (portrait) instead of sizing to its labels (landscape).
    var wide = true
    /// Shows the symbols alone, for a row with no room for words.
    var iconOnly = false

    @State private var switched = 0
    @Environment(\.dynamicTypeSize) private var dynamicType

    var body: some View {
        let layout = dynamicType.isAccessibilitySize && !iconOnly ? AnyLayout(VStackLayout(spacing: Spacing.x3)) : AnyLayout(HStackLayout(spacing: Spacing.x3))
        GlassEffectContainer(spacing: Spacing.x3) {
            layout {
                Button {
                    switched += 1
                    store.setOn(false, store.devices)
                } label: {
                    label("All off", "lightbulb.slash")
                }
                Button {
                    switched += 1
                    store.evening()
                } label: {
                    label("Evening", "moon.stars.fill")
                }
                .tint(Color(red: 0.722, green: 0.420, blue: 0.180))
            }
            .buttonStyle(.glass)
            .controlSize(.large)
        }
        .sensoryFeedback(.press, trigger: switched)
    }

    @ViewBuilder private func label(_ title: String, _ symbol: String) -> some View {
        if iconOnly {
            Label(title, systemImage: symbol).labelStyle(.iconOnly)
        } else {
            Label(title, systemImage: symbol).frame(maxWidth: wide ? .infinity : nil)
        }
    }
}
