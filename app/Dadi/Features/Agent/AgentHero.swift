import SwiftUI

/// The agent sheet's header: the agent's full name in a semibold headline, centred in the sheet and wrapping rather than being cut.
/// Nothing else: no state line (what it is doing is the facts'), no Open thread (The owner: the thread opens from the Agents
/// page and its hold menu) and no hold menu (Stop is held on the agent where agents are listed).
struct AgentHero: View {
    let name: String

    var body: some View {
        Text(name)
            .font(.headline)
            .foregroundStyle(.ink)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .center)
            .accessibilityAddTraits(.isHeader)
    }
}
