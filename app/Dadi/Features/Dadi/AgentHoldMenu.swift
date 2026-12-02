import SwiftUI

/// AgentHoldMenu is the system context menu a hold on a Now tile or a list row opens, the same for both: the thread and the
/// agent's details first, then Mark read while replies wait, then Stop while the agent works or waits (it asks first). This
/// is the only place Stop lives: never in the agent's sheet.
struct AgentHoldMenu: View {
    let entry: AgentEntry
    let open: (String) -> Void
    let details: (String) -> Void
    let markRead: (String) -> Void
    /// Asks to stop the agent's work; shown only while it works or waits.
    let stop: (AgentEntry) -> Void

    var body: some View {
        Section {
            Button { open(entry.id) } label: { Label("Open Thread", systemImage: "bubble.left.and.text.bubble.right") }
            Button { details(entry.id) } label: { Label("Agent Details", systemImage: "info.circle") }
        }
        if entry.unread > 0 {
            Section {
                Button { markRead(entry.id) } label: { Label("Mark as Read", systemImage: "envelope.open") }
            }
        }
        if entry.presence.state != .idle {
            Section {
                Button(role: .destructive) { stop(entry) } label: { Label("Stop", systemImage: "stop.circle") }
            }
        }
    }
}
