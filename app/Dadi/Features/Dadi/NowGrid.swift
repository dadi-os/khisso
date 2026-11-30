import SwiftUI

/// NowGrid is the glass grid of the agents that are working, waiting, have unread replies or leave something open. Few agents get
/// large tiles, many get smaller ones, and the grid springs as agents start, finish and are read. A tap opens the agent's thread;
/// a hold opens the system context menu with a lifted peek. Under Reduce Motion the grid reflows without the spring.
struct NowGrid: View {
    let tiles: [AgentEntry]
    /// The open thread's agent where the list stays beside it (the split view); nil elsewhere.
    let selected: String?
    let open: (String) -> Void
    let details: (String) -> Void
    let markRead: (String) -> Void
    let legend: () -> Void
    /// Asks to stop a working agent.
    let stop: (AgentEntry) -> Void
    @State private var width: CGFloat = 390
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let plan = PresenceGridLayout.plan(count: tiles.count, width: width, large: typeSize.isAccessibilitySize)
        // No GlassEffectContainer: inside one the system draws every glass shape above the tiles' other marks, which hid the
        // working mark's capsule under its tile; the tiles never touch, so a container would merge nothing.
        PresenceGridLayout(columns: plan.columns) {
                ForEach(tiles) { tile in
                    Button { open(tile.id) } label: {
                        PresenceTile(entry: tile, side: plan.side)
                            .padding(.horizontal, Spacing.x3)
                            .padding(.vertical, Spacing.x2)
                            .background(selected == tile.id ? Color.primary.opacity(0.08) : .clear, in: .rect(cornerRadius: Radius.card, style: .continuous))
                            .contentShape(.rect(cornerRadius: Radius.card, style: .continuous))
                    }
                    .buttonStyle(LiftCellStyle())
                    .contentShape(.contextMenuPreview, .rect(cornerRadius: Radius.card, style: .continuous))
                    .contextMenu {
                        AgentHoldMenu(entry: tile, open: open, details: details, markRead: markRead, stop: stop, legend: legend)
                    }
                    .accessibilityActions {
                        AgentHoldMenu(entry: tile, open: open, details: details, markRead: markRead, stop: stop, legend: legend)
                    }
                    .frame(maxWidth: .infinity)
                        .transition(.scale(scale: 0.5).combined(with: .opacity))
                        .accessibilityIdentifier("agent-tile")
                }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .dadiAnimation(Motion.reflow, value: "\(tiles.map(\.id))\(plan.columns)")
    }
}
