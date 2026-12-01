import SwiftUI

/// The agent sheet's header, as an iOS sheet opens on its subject: the agent's 44 pt glass orb on the sheet's 20 pt edge and
/// its full name beside it in a semibold headline, centred on the orb, wrapping onto a second line rather than being cut.
/// Nothing else: no state line (what it is doing is the facts') and no Open thread (Ankur: the thread opens from the Agents
/// page and its hold menu).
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
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
