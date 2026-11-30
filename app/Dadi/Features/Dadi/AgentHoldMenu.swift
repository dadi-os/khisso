import SwiftUI

/// AgentHoldMenu is the system context menu a hold on a tile or a row opens: the thread, the agent's details, Mark read when
/// replies wait, and on a tile the legend of the marks.
struct AgentHoldMenu: View {
    let entry: AgentEntry
    let open: (String) -> Void
    let details: (String) -> Void
    let markRead: (String) -> Void
    /// Opens the legend; nil on a row, whose marks are few.
    var legend: (() -> Void)?

    var body: some View {
        Button { open(entry.id) } label: { Label("Open thread", systemImage: "bubble.left.and.text.bubble.right") }
        Button { details(entry.id) } label: { Label("Agent details", systemImage: "info.circle") }
        if entry.unread > 0 {
            Button { markRead(entry.id) } label: { Label("Mark read", systemImage: "envelope.open") }
        }
        if let legend {
            Button(action: legend) { Label("What the Marks Mean", systemImage: "questionmark.circle") }
        }
    }
}
