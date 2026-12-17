import SwiftUI

/// WorkingMark is the one view that says "this agent is busy" on its icon, wherever the agent sits (a pinned tile, a list
/// row): a small material capsule on the icon's shoulder holding Thaali's three dots (ProcessingMark, the same mark as
/// the thread's status pill). While the agent works the dots flow, the only motion on the page; while it waits they are
/// parked, at rest on the line, and they glide between the two as the pill's do, so waiting reads as held and not as work.
/// The agent thinking or running a tool looks the same.
struct WorkingMark: View {
    /// The agent waits: the dots are parked.
    var waiting = false
    /// How large the dots are drawn against ProcessingMark's own size: 1.2 on a tile, smaller on a row's icon.
    var scale: CGFloat = 1.2

    var body: some View {
        ProcessingMark(scale: scale, parked: waiting)
        .padding(.horizontal, Spacing.x2 * scale / 1.2)
        .padding(.vertical, Spacing.x1 * scale / 1.2)
        .background(.thinMaterial, in: .capsule)
        .overlay(Capsule().strokeBorder(Color.sageDeep.opacity(0.18), lineWidth: 0.5))
        .accessibilityHidden(true)
    }
}
