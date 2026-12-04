import SwiftUI

/// PowerButton is dadi's power control (Thaali's PowerGlass, its spec in thaali src/shared/ui/PowerButton.md), a round Liquid
/// Glass button holding the power symbol at 42% of its diameter: on the System page's bar, in the page-header family, it
/// powers dadi off; under the mark, 112 pt, it is the hero that connects. Its glass is the system's clear glass in both
/// schemes; only the hero carries colour, a light green hue that invites the press. Lit while dadi is on, the symbol is
/// sage; off, it is quiet ink. The press is the glass's own interactive response, with a medium haptic. Reduce Transparency
/// frosts the glass as the system does; Reduce Motion makes the change instant.
struct PowerButton: View {
    /// Whether dadi is on: the symbol is sage.
    let lit: Bool
    /// What a press does, read by VoiceOver: "Power off dadi", "Connect to dadi".
    let label: String
    var size: CGFloat = 44
    /// The glass takes a light green hue: the mark screen's hero, not the bar's quiet control.
    var tinted = false
    /// Powers dadi off, or connects.
    let action: () -> Void

    @ReducedMotion private var reduced
    @Environment(\.colorScheme) private var scheme
    @State private var presses = 0

    /// The hero's green, lighter in dark so the glass still reads as glass.
    private var tint: Color { scheme == .dark ? Color(red: 0.373, green: 0.812, blue: 0.494).opacity(0.16) : Color(red: 0.247, green: 0.639, blue: 0.353).opacity(0.22) }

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
                .foregroundStyle(lit ? Color.sageDeep : Color.inkMuted)
                .frame(width: size, height: size)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .glassEffect(tinted ? .regular.tint(tint).interactive() : .regular.interactive(), in: .circle)
        .sensoryFeedback(.press, trigger: presses)
        .accessibilityLabel(label)
        .accessibilityValue(lit ? "On" : "Off")
        .animation(reduced ? nil : Motion.settle, value: lit)
    }
}
