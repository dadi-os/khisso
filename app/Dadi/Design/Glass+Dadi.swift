import SwiftUI

/// Glass+Dadi names the glass treatments the app shares, so a direction can change them in one place.
extension Glass {
    /// A control coloured by what it stands for (a lit lamp, an agent's hue), lightly: the glass tinted at `strength`, reacting to touch.
    static func dadiHued(_ hue: Color, strength: Double = 0.18) -> Glass { .regular.tint(hue.opacity(strength)).interactive() }
}
