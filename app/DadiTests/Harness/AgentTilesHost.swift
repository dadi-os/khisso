import SwiftUI
@testable import Khisso

/// Every catalogue icon on a tile, at the grid's three sizes, so a symbol that sits off centre or crowds its tile shows;
/// under them the glass menu at rest and narrowed.
struct AgentTilesHost: View {
    /// Names that land on each of the eight hues, so every tint is drawn.
    private static let names = ["cse-431-specialist", "finance-specialist", "health-specialist", "fliks-gg-project-manager", "career-manager",
                                "seas-research-manager", "coding-manager", "networking-specialist"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.x4) {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(36), spacing: Spacing.x2), count: 9), spacing: Spacing.x2) {
                    ForEach(Array(PresenceTests.catalogue.enumerated()), id: \.offset) { index, key in
                        AgentTile(name: Self.names[index % Self.names.count], icon: key, size: 36)
                    }
                }
                HStack(alignment: .bottom, spacing: Spacing.x4) {
                    ForEach([116, 72, 50, 29] as [CGFloat], id: \.self) { size in
                        AgentTile(name: "cse-431-specialist", icon: "graduation-cap", size: size, glass: size > 40)
                    }
                    AgentTile(name: "fliks-gg-project-manager", icon: "gamepad", size: 72, glass: true)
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
