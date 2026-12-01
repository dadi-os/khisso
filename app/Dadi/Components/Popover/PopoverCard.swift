import SwiftUI

/// PopoverCard is one card of a popover (the agent sheet, a routine, a helper task), as Thaali's popover draws its inset sections: a title (and how many it holds,
/// when that is worth saying) over its rows, on the near-white card Chaavi's rows use (thin material over the field, a hairline in the rule colour), 16 pt in from the card's sides. It is a plain stack, not a list
/// section, so every control inside it is its own tap target. A card with no title (the charter) is its rows alone.
struct PopoverCard<Content: View>: View {
    /// The card's title; nil draws no header.
    var title: String?
    /// How many rows it holds, when that is a fact worth showing ("2 active").
    var count: String?
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let title {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.x2) {
                    Text(title).font(.footnote.weight(.semibold)).foregroundStyle(.ink).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                    if let count { Text(count).font(.footnote).foregroundStyle(.inkMuted).monospacedDigit() }
                }
                .padding(.top, Spacing.x3)
                .padding(.bottom, Spacing.x1)
            }
            content()
        }
        .padding(.horizontal, Spacing.x4)
        .padding(.bottom, title == nil ? 0 : Spacing.x2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.thinMaterial, in: .rect(cornerRadius: Radius.control, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: Radius.control, style: .continuous).strokeBorder(Color.rule, lineWidth: 0.5) }
    }
}
