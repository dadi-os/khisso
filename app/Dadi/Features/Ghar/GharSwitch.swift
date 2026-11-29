import SwiftUI

/// Text inks drawn from a light's color, for text sitting on that light.
enum GharInk {
    /// Secondary text: the light's own color darkened, or lightened in Dark
    /// Mode.
    static func soft(_ light: LightColor, _ scheme: ColorScheme) -> Color {
        scheme == .dark ? light.mixed(with: .white, by: 0.35).color : light.mixed(with: .black, by: 0.58).color
    }

    /// Primary text on a fill of the light's color.
    static func deep(_ light: LightColor) -> Color {
        light.mixed(with: .black, by: 0.77).color
    }
}

/// The Ghar switch: a sage track with a white knob that slides across, with a
/// tap of haptic feedback.
struct GharSwitch: View {
    let isOn: Bool
    let label: String
    let action: () -> Void

    @Environment(\.colorScheme) private var scheme
    @State private var taps = 0

    var body: some View {
        Button {
            taps += 1
            action()
        } label: {
            Capsule()
                .fill(isOn ? (scheme == .dark ? Color.sage : .sageDeep) : Color.inkFaint.opacity(0.6))
                .frame(width: 54, height: 32)
                .overlay(alignment: isOn ? .trailing : .leading) {
                    Circle()
                        .fill(.white)
                        .frame(width: 26, height: 26)
                        .shadow(color: .black.opacity(0.18), radius: 1.5, y: 1)
                        .padding(3)
                }
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .animation(.spring(response: 0.32, dampingFraction: 0.78), value: isOn)
        .sensoryFeedback(.press, trigger: taps)
        .accessibilityLabel(label)
        .accessibilityValue(isOn ? "On" : "Off")
        .accessibilityAddTraits(.isToggle)
    }
}
