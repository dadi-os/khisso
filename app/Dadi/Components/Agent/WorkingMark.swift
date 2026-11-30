import SwiftUI

/// WorkingMark is the one view that says "this agent is working" on a tile: Thaali's lane mark (LaneMark) in a small material
/// capsule on the tile's shoulder, drawn 1.4 times its own size so the three dots read as dots against the tile. The lab's rim light is retired.
struct WorkingMark: View {
    /// Whether the agent is thinking rather than working through a tool.
    let thinking: Bool

    var body: some View {
        LaneMark(thinking: thinking)
            .scaleEffect(1.4)
            .frame(width: ProcessingMark.size.width * 1.4, height: ProcessingMark.size.height * 1.4)
            .padding(.horizontal, Spacing.x2)
            .padding(.vertical, Spacing.x1)
            .background(.thinMaterial, in: .capsule)
            .overlay(Capsule().strokeBorder(Color.sageDeep.opacity(0.18), lineWidth: 0.5))
    }
}
