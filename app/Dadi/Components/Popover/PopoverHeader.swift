import SwiftUI

/// The header of a popover opened from the agent sheet (a routine, a reminder, a helper task), in the agent sheet's language:
/// a 44 pt glass tile holding the thing's symbol beside its full title in a semibold headline, on one line and centred
/// together; a long title wraps beside the tile rather than being cut.
struct PopoverHeader: View {
    /// The SF Symbol in the tile.
    let symbol: String
    let title: String

    var body: some View {
        HStack(spacing: Spacing.x3) {
            let shape = RoundedRectangle(cornerRadius: AgentTile.corner(44), style: .continuous)
            Image(systemName: symbol)
                .font(.title3.weight(.semibold))
                .foregroundStyle(Color.ink.opacity(0.82))
                .frame(width: 44, height: 44)
                .background(Color.sage.opacity(0.18), in: shape)
                .glassEffect(.regular.tint(.sage.opacity(0.12)), in: shape)
                .accessibilityHidden(true)
            Text(title)
                .font(.headline)
                .foregroundStyle(.ink)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
        }
        .frame(maxWidth: .infinity, alignment: .center)
    }
}
