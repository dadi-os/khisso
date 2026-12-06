import SwiftUI

/// A group's brightness as a system slider between the dim and bright sun, tinted in its mixed light. Sliding sets every
/// light at once, sent when let go.
struct LevelBar: View {
    let summary: GharHouse.Summary
    let commit: (Int) -> Void

    @State private var dragging: Double?

    var body: some View {
        let lit = summary.on > 0
        let level = dragging ?? Double(lit ? (summary.level > 0 ? summary.level : 100) : 0)
        HStack(spacing: Spacing.x3) {
            Image(systemName: "sun.min").foregroundStyle(.secondary)
            Slider(value: Binding { level } set: { dragging = $0 }, in: 0...100) { editing in
                guard !editing, let dragging else { return }
                commit(Int(max(1, dragging).rounded()))
                self.dragging = nil
            }
            .tint((summary.color ?? .white(kelvin: GharLayout.defaultKelvin)).color)
            Image(systemName: "sun.max.fill").foregroundStyle(.secondary)
        }
        .frame(minHeight: 44)
        .sensoryFeedback(.pick, trigger: Int(level / 10))
        .accessibilityElement()
        .accessibilityLabel("Brightness")
        .accessibilityValue(lit ? "\(Int(level)) percent" : "Off")
        .accessibilityAdjustableAction { direction in
            commit(Int(min(100, max(1, level + (direction == .increment ? 10 : -10)))))
        }
    }
}
