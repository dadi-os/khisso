import SwiftUI

/// The header of a popover opened from the agent sheet (a reminder, a helper task), in the agent sheet's language:
/// a 44 pt glass tile holding the thing's symbol beside its full title in a semibold headline, on one line and centred
/// together; a long title wraps beside the tile rather than being cut, unless `oneLine` keeps it to one line (an address).
/// A `description` (a helper's purpose) sits under them in full, centred, in quieter type.
struct PopoverHeader: View {
    /// The SF Symbol in the tile.
    let symbol: String
    let title: String
    /// A letter drawn in the tile instead of the symbol (a workspace is its name's first letter).
    var letter: String?
    /// Keeps the title to one line, cut at the end.
    var oneLine = false
    /// What the thing is for, in full under the title.
    var description: String?

    var body: some View {
        VStack(spacing: Spacing.x2) {
            line
            if let description {
                Text(description)
                    .font(.subheadline)
                    .foregroundStyle(.inkMuted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    @ViewBuilder
    private var glyph: some View {
        if let letter { Text(letter.uppercased()) } else { Image(systemName: symbol) }
    }

    private var line: some View {
        HStack(spacing: Spacing.x3) {
            let shape = RoundedRectangle(cornerRadius: AgentTile.corner(44), style: .continuous)
            glyph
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
                .lineLimit(oneLine ? 1 : nil)
                .fixedSize(horizontal: false, vertical: !oneLine)
                .accessibilityAddTraits(.isHeader)
        }
        .frame(maxWidth: .infinity, alignment: .center)
    }
}
