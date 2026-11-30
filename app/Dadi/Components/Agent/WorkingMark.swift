import SwiftUI

/// WorkingMark is the one view that says "this agent is working" on a tile: Thaali's three flowing dots (ProcessingMark, the
/// same ellipsis as the thread's chip) in a small material capsule on the tile's shoulder, drawn 1.2 times their own size so
/// they read as dots against the tile. It is the only motion: the agent thinking or running a tool looks the same.
struct WorkingMark: View {
    var body: some View {
        ProcessingMark(scale: 1.2)
            .padding(.horizontal, Spacing.x2)
            .padding(.vertical, Spacing.x1)
            .background(.thinMaterial, in: .capsule)
            .overlay(Capsule().strokeBorder(Color.sageDeep.opacity(0.18), lineWidth: 0.5))
    }
}
