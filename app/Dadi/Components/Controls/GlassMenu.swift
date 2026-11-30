import SwiftUI

/// GlassMenu is the one control that stands for a choice, in place of a row of chips: a glass button with a symbol that
/// opens a system Menu. While a choice narrows the page it turns prominent and names the choice, as Mail's filter does,
/// so the page needs no other row to say so.
struct GlassMenu<Content: View>: View {
    /// What the menu is for, read by VoiceOver.
    let title: String
    let symbol: String
    /// The narrowing choice's name; nil while the page shows everything.
    var active: String?
    @ViewBuilder let content: () -> Content

    var body: some View {
        if let active {
            Menu(content: content) { Label(active, systemImage: symbol).labelStyle(.titleAndIcon) }
                .buttonStyle(.glassProminent)
                .accessibilityLabel(title)
                .accessibilityValue(active)
        } else {
            Menu(content: content) { Label(title, systemImage: symbol).labelStyle(.iconOnly) }
                .buttonStyle(.glass)
        }
    }
}
