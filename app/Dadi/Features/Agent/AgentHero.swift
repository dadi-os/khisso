import SwiftUI

/// The agent sheet's header: the agent's 44 pt glass orb and its full name beside it in a semibold headline, on one line and
/// centred together in the sheet; a long name wraps onto a second line beside the orb rather than being cut.
/// Nothing else: no state line (what it is doing is the facts'), no Open thread (Ankur: the thread opens from the Agents
/// page and its hold menu) and no hold menu (Stop is held on the agent where agents are listed).
struct AgentHero: View {
    let name: String
    /// The agent's catalogue icon.
    let icon: String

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
    }
}
