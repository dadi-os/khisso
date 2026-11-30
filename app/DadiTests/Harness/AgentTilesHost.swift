import SwiftUI
@testable import Khisso

/// Every catalogue icon on the glass tile, at the grid's sizes, so a symbol that sits off centre or crowds its tile shows;
/// under them the glass menu at rest and narrowed.
struct AgentTilesHost: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.x4) {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(36), spacing: Spacing.x2), count: 9), spacing: Spacing.x2) {
                    ForEach(Array(PresenceTests.catalogue.enumerated()), id: \.offset) { index, key in
                        AgentTile(icon: key, size: 36)
                    }
                }
                HStack(alignment: .bottom, spacing: Spacing.x4) {
                    ForEach([116, 72, 50, 29] as [CGFloat], id: \.self) { size in
                        AgentTile(icon: "graduation-cap", size: size, interactive: size > 40)
                    }
                    AgentTile(icon: "gamepad", size: 72, interactive: true)
                }
                HStack(spacing: Spacing.x3) {
                    GlassMenu(title: "Filter", symbol: "line.3.horizontal.decrease") { Button("All") {} }
                    GlassMenu(title: "Filter", symbol: "line.3.horizontal.decrease", active: "Working") { Button("All") {} }
                    GlassMenu(title: "Tags", symbol: "tag", active: "Bedroom") { Button("Everywhere") {} }
                }
            }
            .padding(Spacing.x4)
        }
        .background(Color.bone)
    }
}
