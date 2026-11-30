import SwiftUI

/// The agent sheet's header, as Thaali's popover pins it: the agent's tile, its name and Open thread, centred and compact. No
/// situation line under the name: what the agent is doing is the facts' (Now, Thinking, Waiting on).
struct AgentHero: View {
    let name: String
    /// The agent's catalogue icon.
    let icon: String
    /// Closes the sheet and opens the agent's thread.
    let openThread: () -> Void

    var body: some View {
        VStack(spacing: Spacing.x2) {
            AgentTile(icon: icon, size: 40)
                .accessibilityHidden(true)
            Text(name)
                .font(.headline)
                .foregroundStyle(.ink)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Button("Open thread", action: openThread)
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .tint(.sageDeep)
        }
        .frame(maxWidth: .infinity)
    }
}
