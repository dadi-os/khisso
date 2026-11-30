import SwiftUI

/// PressableCell is the press of a Now tile or an Agents row, the one target that covers its whole cell (icon, name and line):
/// the cell settles to 96 percent on a quick spring and brightens a touch the moment a finger lands, with a soft tick, and
/// springs back when the finger lifts early; holding on hands over to the system context menu, which lifts the same cell.
/// Under Reduce Motion the cell does not scale, and the system's menu is the only motion.
struct PressableCell: ButtonStyle {
    @ReducedMotion private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.96 : 1)
            .brightness(configuration.isPressed ? 0.03 : 0)
            .animation(reduceMotion ? nil : .spring(response: 0.22, dampingFraction: 0.75), value: configuration.isPressed)
            .sensoryFeedback(.touch, trigger: configuration.isPressed) { _, pressed in pressed }
    }
}
