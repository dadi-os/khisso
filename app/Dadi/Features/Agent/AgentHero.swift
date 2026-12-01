import SwiftUI

/// The agent sheet's header: the agent's 44 pt glass orb and its full name beside it in a semibold headline, on one line and
/// centred together in the sheet; a long name wraps onto a second line beside the orb rather than being cut.
/// Nothing else: no state line (what it is doing is the facts') and no Open thread (Ankur: the thread opens from the Agents
/// page and its hold menu).
struct AgentHero: View {
    let name: String
    /// The agent's catalogue icon.
    let icon: String
    /// Asks to stop the agent; nil while there is nothing to stop. Offered from a hold on the header, the touch form of
    /// Thaali's right-click on its popover header.
    let stop: (() -> Void)?

    var body: some View {
        HStack(spacing: Spacing.x3) {
            AgentTile(icon: icon, size: 44)
            Text(name)
                .font(.headline)
                .foregroundStyle(.ink)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .contentShape(.contextMenuPreview, .capsule)
        .contextMenu {
            if let stop {
                Button(role: .destructive, action: stop) { Label("Stop Agent", systemImage: "stop.circle") }
            }
        }
    }
}
