import SwiftUI

/// A page's name in a glass bubble, as thaali's pane header.
struct NameBubble: View {
    let title: String
    /// Opens the page's details when the name is tapped; nil for a page with none.
    var details: (() -> Void)?
    /// The symbol after the name: a chevron right when it opens details, or
    /// the caller's, as a menu's chevron down.
    var accessory: String?

    var body: some View {
        let symbol = accessory ?? (details == nil ? nil : "chevron.right")
        let label = HStack(spacing: Spacing.x1) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.ink)
                .lineLimit(1)
            if let symbol {
                Image(systemName: symbol)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.inkFaint)
            }
        }
        .padding(.horizontal, Spacing.x3)
        .padding(.vertical, Spacing.x2)
        .frostedBacking(.capsule)
        .glassEffect(symbol == nil ? .regular : .regular.interactive(), in: .capsule)
        if let details {
            Button(action: details) { label }
                .buttonStyle(.plain)
                .accessibilityHint("Shows details and activity")
        } else {
            label
        }
    }
}
