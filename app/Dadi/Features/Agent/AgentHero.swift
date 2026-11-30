import SwiftUI

/// The agent sheet's opening row, as Contacts opens a card: the agent's tile beside its name over its one situation line, so the sheet
/// says who and how it stands before anything else. Custom because no system view pairs an avatar with a status line.
struct AgentHero: View {
    let name: String
    /// The agent's catalogue icon.
    let icon: String
    let tone: SituationTone
    let text: String

    var body: some View {
        HStack(spacing: Spacing.x4) {
            AgentTile(name: name, icon: icon, size: 64)
            VStack(alignment: .leading, spacing: Spacing.x1) {
                Text(name).font(.title3.weight(.semibold)).foregroundStyle(.ink)
                SituationLine(tone: tone, text: text)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
