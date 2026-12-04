import SwiftUI

/// GlassMenu is the one control that stands for a choice, in place of a row of chips: a glass button with a symbol that
/// opens a system Menu. While a choice narrows the page it turns prominent and names the choice, as Mail's filter does,
/// so the page needs no other row to say so. The label is a plain stack so a navigation bar, which draws a Label icon-only, still shows the name.
struct GlassMenu<Content: View>: View {
    /// What the menu is for, read by VoiceOver.
    let title: String
    let symbol: String
    /// The narrowing choice's name; nil while the page shows everything.
    var active: String?
    @ViewBuilder let content: () -> Content

    var body: some View {
        if let active {
            // Room either side of the name and between it and the symbol, and a full 44 pt to press.
            Menu(content: content) {
                HStack(spacing: Spacing.x2) { Image(systemName: symbol); Text(active).lineLimit(1) }
                    .padding(.horizontal, Spacing.x2)
                    .frame(minHeight: 44)
                    .contentShape(.capsule)
            }
                .buttonStyle(.glassProminent)
                .accessibilityIdentifier(title)
                .accessibilityLabel(title)
                .accessibilityValue(active)
        } else {
            Menu(content: content) { Label(title, systemImage: symbol).labelStyle(.iconOnly) }
                .buttonStyle(.glass)
                .accessibilityIdentifier(title)
        }
    }
}
