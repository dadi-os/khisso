import SwiftUI

/// GharPowerButton is a group's switch as one glass power button with three readings, Thaali's group switch on the phone:
/// off is bare glass in the ink; on is the glass tinted in the lit lights' own colour with the symbol in it; mixed (some on)
/// keeps the symbol in their colour on bare glass. One press turns every light off when any is on, else all on
/// (GharHouse.switching), which the caller sends.
struct GharPowerButton: View {
    let summary: GharHouse.Summary
    /// The group's name for VoiceOver ("Switch Kitchen off"); nil reads "Switch off".
    let name: String?
    let action: () -> Void

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let light = summary.color ?? .white(kelvin: GharLayout.defaultKelvin)
        let ink = scheme == .dark ? light.color : light.mixed(with: .black, by: 0.45).color
        let power = summary.power ?? .off
        Button(action: action) {
            Image(systemName: "power")
                .font(.body.weight(.semibold))
                .foregroundStyle(power == .off ? Color.primary : ink)
                .frame(width: 44, height: 44)
                .contentShape(.circle)
                .glassEffect(power == .on ? .regular.tint(light.color.opacity(scheme == .dark ? 0.35 : 0.5)).interactive() : .regular.interactive(), in: .circle)
        }
        .buttonStyle(.plain)
        .dadiAnimation(Motion.settle, value: power)
        .accessibilityLabel(power == .off ? "Switch \(name.map { "\($0) " } ?? "")on" : "Switch \(name.map { "\($0) " } ?? "")off")
        .accessibilityValue(GharHouse.line(summary))
    }
}
