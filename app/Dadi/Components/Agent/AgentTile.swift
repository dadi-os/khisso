import SwiftUI

/// AgentTile is an agent's avatar: one glass orb in a continuous rounded square (36 percent corners), the same material for
/// every agent, holding the SF Symbol of the icon the agent chose in a fixed frame half the side, so the glyph alone tells
/// agents apart and every symbol keeps the same inset at every size. It matches Thaali's `.agent-avatar` (c237a82).
///
/// The base is the system Liquid Glass, which refracts the field beneath; system glass alone reads as flat frost, so the
/// orb's body is drawn over it as Thaali draws it: a sage body gradient, a specular highlight following the top corners, a
/// caustic glow resting on the bottom edge, a bright top rim and a dark bottom rim, a soft inner glow and a hairline
/// outline. Small tiles (under 32 pt) drop the caustic and the inner glow, as Thaali's 24 px orb does.
struct AgentTile: View {
    /// The agent's catalogue key (`AgentRecord.icon`); empty while the roster has not listed the agent, which draws the bare
    /// orb, as Thaali does.
    let icon: String
    var size: CGFloat = 40
    /// Makes the glass react to touch, for a tile that is itself the control.
    var interactive = false

    @Environment(\.colorScheme) private var scheme

    /// The tile's corner radius at `size`.
    static func corner(_ size: CGFloat) -> CGFloat { size * 0.36 }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Self.corner(size), style: .continuous)
        let dark = scheme == .dark
        let rich = size >= 32
        ZStack {
            shape.fill(LinearGradient(stops: dark
                ? [.init(color: .sage.opacity(0.14), location: 0), .init(color: .sage.opacity(0.08), location: 0.5), .init(color: .sage.opacity(0.16), location: 1)]
                : [.init(color: .white.opacity(0.40), location: 0), .init(color: .sageLine.opacity(0.28), location: 0.5), .init(color: .sage.opacity(0.52), location: 1)],
                startPoint: .top, endPoint: .bottom))
            if rich {
                Ellipse()
                    .fill(RadialGradient(colors: [.white.opacity(dark ? 0.24 : 0.75), .white.opacity(0)], center: .center, startRadius: 0, endRadius: size * 0.32))
                    .frame(width: size * 0.64, height: size * 0.34)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .offset(y: size * 0.08)
            }
            UnevenRoundedRectangle(topLeadingRadius: Self.corner(size) - 2, bottomLeadingRadius: size * 0.3, bottomTrailingRadius: size * 0.3, topTrailingRadius: Self.corner(size) - 2, style: .continuous)
                .fill(LinearGradient(colors: [.white.opacity(dark ? 0.24 : 0.92), .white.opacity(dark ? 0.02 : 0.08)], startPoint: .top, endPoint: .bottom))
                .frame(height: size * (rich ? 0.46 : 0.4))
                .padding(2)
                .frame(maxHeight: .infinity, alignment: .top)
            if rich {
                shape.strokeBorder(.white.opacity(0.45), lineWidth: 4).blur(radius: 3)
            }
            shape.strokeBorder(LinearGradient(stops: [
                .init(color: .white.opacity(dark ? 0.32 : 0.9), location: 0),
                .init(color: .white.opacity(0), location: 0.2),
                .init(color: .clear, location: 0.8),
                .init(color: (dark ? Color.black.opacity(0.5) : Color.ink.opacity(0.18)), location: 1),
            ], startPoint: .top, endPoint: .bottom), lineWidth: 1)
            shape.strokeBorder(Color.sageDeep.opacity(0.2), lineWidth: 0.5)
            if !icon.isEmpty {
                Image(systemName: AgentIconCatalogue.symbol(icon))
                    .resizable()
                    .fontWeight(.semibold)
                    .scaledToFit()
                    .frame(width: size * 0.5, height: size * 0.5)
                    .foregroundStyle(Color.ink.opacity(dark ? 0.92 : 0.82))
            }
        }
        .frame(width: size, height: size)
        .clipShape(shape)
        .glassEffect(interactive ? .regular.tint(.sage.opacity(0.12)).interactive() : .regular.tint(.sage.opacity(0.12)), in: shape)
        .shadow(color: .black.opacity(dark ? 0.3 : 0.1), radius: 0.5, y: 1)
        .shadow(color: .black.opacity(dark ? 0.3 : 0.08), radius: 4, y: 3)
        .accessibilityHidden(true)
    }
}
