import SwiftUI

/// An agent's name wherever a run names one: a button that opens that agent's sheet. Ankur has no sheet, so his name
/// (`agentId` nil) is plain text.
struct AgentLink: View {
    /// The agent it opens; nil is Ankur.
    let agentId: String?
    let name: String
    /// Opens the agent's sheet.
    let select: (String) -> Void

    var body: some View {
        if let agentId {
            Button { select(agentId) } label: {
                Text(name).fontWeight(.semibold).foregroundStyle(.sageDeep)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Shows \(name)")
        } else {
            Text(name)
        }
    }
}
