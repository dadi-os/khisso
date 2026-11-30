import SwiftUI

/// AgentTile is an agent's avatar as Thaali draws it: a rounded square (continuous corners, 29 percent of its side) in the
/// hue hashed from its name, holding the SF Symbol of the icon the agent chose. The symbol is scaled to fit a fixed square
/// frame half the side, so every symbol has the same inset on all four sides at every size. `glass` draws the tile as
/// tinted interactive glass, for a tile that is itself the control.
struct AgentTile: View {
    let name: String
    /// The agent's catalogue key (`AgentRecord.icon`).
    let icon: String
    var size: CGFloat = 40
    /// Draws the tile as tinted glass instead of a flat wash.
    var glass = false

    @Environment(\.colorScheme) private var scheme

    /// The tile's corner radius at `size`.
    static func corner(_ size: CGFloat) -> CGFloat { size * 0.29 }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Self.corner(size), style: .continuous)
        let glyph = Image(systemName: AgentIconCatalogue.symbol(icon))
            .resizable()
            .fontWeight(.semibold)
            .scaledToFit()
            .frame(width: size * 0.5, height: size * 0.5)
            .foregroundStyle(AgentTint.ink(name, scheme))
            .frame(width: size, height: size)
        Group {
            if glass {
                glyph.glassEffect(.regular.tint(AgentTint.fill(name, scheme).opacity(0.9)).interactive(), in: shape)
            } else {
                glyph.background(AgentTint.fill(name, scheme), in: shape)
            }
        }
        .accessibilityHidden(true)
    }
}
