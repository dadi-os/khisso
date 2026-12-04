import SwiftUI

/// PopoverCard is one card of a popover (the agent sheet, a reminder, a helper task), as Thaali's popover draws its inset sections: its
/// title as the compact SectionHeader (with how many it holds, when that is worth saying) over its rows, on the near-white card Chaavi's rows use (thin material over the field, a hairline in the rule colour), 16 pt in from the card's sides. It is a plain stack, not a list
/// section, so every control inside it is its own tap target. A card with no title (the charter) is its rows alone.
struct PopoverCard<Content: View>: View {
    /// The card's title; nil draws no header.
    var title: String?
    /// How many rows it holds, when that is a fact worth showing ("2 active").
    var count: String?
    /// Its rows reach the card's sides and pad themselves 16 pt in, so a row a hold lifts (a HoldCell with the card's
    /// `Radius.control` corners) is the card's full width and the lifted shape is the card's own.
    var flush = false
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let title {
                SectionHeader(title: title, count: count, compact: true).padding(.horizontal, flush ? Spacing.x4 : 0)
            }
            content()
        }
        .padding(.horizontal, flush ? 0 : Spacing.x4)
        .padding(.bottom, title == nil ? 0 : Spacing.x2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.thinMaterial, in: .rect(cornerRadius: Radius.control, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: Radius.control, style: .continuous).strokeBorder(Color.rule, lineWidth: 0.5) }
    }
}
