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

