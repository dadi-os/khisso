import SwiftUI

/// PresenceLegend says what every mark on the Agents page means, each beside the mark itself, drawn by the same views the grid
/// uses. It opens from the filter menu and from a tile's hold menu, as a sheet.
struct PresenceLegend: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("In Now") {
                    row(Presence(state: .working, activity: "Reading piazza.com", waitingOn: [], standing: nil, since: nil), title: "Working",
                        text: "Its run is taking a step. A soft light travels round the tile while it works, and the line says what it is doing.")
                    row(Presence(state: .waiting, activity: "Waiting on a browser helper", waitingOn: [], standing: nil, since: nil), title: "Waiting",
                        text: "Its run paused on a helper or another agent: a still ring and the word Waiting. Hold the tile to see on whom. It wakes by itself.")
                    row(.quiet, unread: 2, title: "Unread replies", text: "The count of its messages you have not read. It stays in Now until you read them.")
                    row(Self.open(.needsInput), title: "Needs your input", text: "Its newest message asks you something. Shown apart from the state: an idle agent can need you.")
                    row(Self.open(.blocked), title: "Blocked", text: "Its newest message says it cannot go on without something from you.")
                }
                Section("In Agents") {
                    plain(icon: "clock", title: Text("Idle").font(.headline), text: "Nothing running and nothing unread. Every other agent is listed under Agents.")
                    plain(icon: "stop.circle", title: Label("Stopped", systemImage: "stop.fill").font(.headline).foregroundStyle(Color.lateInk),
                          text: "You stopped its job. It is listed under Agents with this mark until it runs again.")
                }
            }
            .navigationTitle("What the Marks Mean")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done", systemImage: "checkmark") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }

    /// A presence that leaves a standing open.
    private static func open(_ kind: Standing.Kind) -> Presence {
        Presence(state: .idle, activity: nil, waitingOn: [], standing: Standing(kind: kind, seq: 0, content: "", at: .now), since: nil)
    }

    private func row(_ presence: Presence, unread: Int = 0, title: String, text: String) -> some View {
        let thread = unread == 0 ? nil : ThreadSummary(agentId: "example", agentName: "example", lastMessage: "", lastAt: .now, fromUser: false, unread: unread, readSeq: nil)
        let entry = AgentEntry(id: "example", name: "example-agent", icon: "sparkles", presence: presence, thought: nil, overdue: false, thread: thread)
        return HStack(alignment: .center, spacing: Spacing.x4) {
            PresenceTile(entry: entry, side: 40, showsName: false).frame(width: 64)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                Text(text).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, Spacing.x2)
    }

    private func plain(icon: String, title: some View, text: String) -> some View {
        HStack(alignment: .top, spacing: Spacing.x4) {
            AgentTile(name: "example-agent", icon: icon, size: 42).frame(width: 64)
            VStack(alignment: .leading, spacing: 3) {
                title
                Text(text).font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }
}
