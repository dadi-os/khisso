import SwiftUI

/// The agent sheet's header, laid out as an iOS sheet opens on its subject (Contacts' card, Find My's person): the agent's
/// glass orb at 44 pt on the sheet's 20 pt edge, its full name beside it in a semibold headline on one line, and Open thread as
/// a compact prominent glass capsule at the trailing edge. Nothing about its state: what it is doing is the facts' (Now,
/// Waiting on). When the full name and the button do not fit on one line (a long name, accessibility sizes), the button moves
/// under the name rather than cutting it.
struct AgentHero: View {
    let name: String
    /// The agent's catalogue icon.
    let icon: String
    /// Closes the sheet and opens the agent's thread.
    let openThread: () -> Void

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.x3) {
                identity(fixed: true)
                Spacer(minLength: Spacing.x2)
                open
            }
            VStack(alignment: .leading, spacing: Spacing.x3) {
                identity(fixed: false)
                open
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The orb and the name: on one line at its full width when `fixed`, else wrapping onto a second line under a long name.
    private func identity(fixed: Bool) -> some View {
        HStack(spacing: Spacing.x3) {
            AgentTile(icon: icon, size: 44)
            Text(name)
                .font(.headline)
                .foregroundStyle(.ink)
                .lineLimit(fixed ? 1 : 2)
                .fixedSize(horizontal: fixed, vertical: !fixed)
                .accessibilityAddTraits(.isHeader)
        }
    }

    private var open: some View {
        Button(action: openThread) {
            Text("Open thread").font(.subheadline.weight(.semibold))
        }
        .buttonStyle(.glassProminent)
        .tint(.sageDeep)
        .controlSize(.regular)
        .fixedSize()
    }
}
