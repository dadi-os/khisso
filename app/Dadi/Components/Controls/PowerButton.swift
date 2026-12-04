import SwiftUI

/// PowerButton is dadi's power control (Thaali's PowerGlass, its spec in thaali src/shared/ui/PowerButton.md), a round Liquid
/// Glass button holding the power symbol at 42% of its diameter: on the System page's bar, in the page-header family, it
/// powers dadi off; under the mark, 112 pt, it is the hero that connects. Lit while dadi is on, the glass takes a green hue
/// and the symbol is deep green with a soft glow (pale green in dark); off, it is clear glass with a quiet symbol. The press
/// is the glass's own interactive response, with a medium haptic. Reduce Transparency frosts the glass as the system does;
/// Reduce Motion makes the change of hue instant.
struct PowerButton: View {
    /// Whether dadi is on: the glass is green.
    let lit: Bool
    /// What a press does, read by VoiceOver: "Power off dadi", "Connect to dadi".
    let label: String
    var size: CGFloat = 44
    /// Powers dadi off, or connects.
    let action: () -> Void

    @ReducedMotion private var reduced
    @Environment(\.colorScheme) private var scheme
    @State private var presses = 0

    /// The green the lit glass takes, and the symbol on it, in light and in dark.
    private var tint: Color { scheme == .dark ? Color(red: 0.373, green: 0.812, blue: 0.494).opacity(0.3) : Color(red: 0.247, green: 0.639, blue: 0.353).opacity(0.34) }
    private var litInk: Color { scheme == .dark ? Color(red: 0.788, green: 0.961, blue: 0.835) : Color(red: 0.078, green: 0.314, blue: 0.165) }

    var body: some View {
        Button {
            presses += 1
            action()
        } label: {
            Image(systemName: "power")
                .resizable()
                .fontWeight(.medium)
                .scaledToFit()
                .frame(width: size * 0.42, height: size * 0.42)
                .foregroundStyle(lit ? litInk : Color.inkMuted)
                .shadow(color: litInk.opacity(lit ? 0.45 : 0), radius: 4)
                .frame(width: size, height: size)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .glassEffect(lit ? .regular.tint(tint).interactive() : .regular.interactive(), in: .circle)
        .sensoryFeedback(.press, trigger: presses)
        .accessibilityLabel(label)
        .accessibilityValue(lit ? "On" : "Off")
        .animation(reduced ? nil : Motion.settle, value: lit)
    }
}
