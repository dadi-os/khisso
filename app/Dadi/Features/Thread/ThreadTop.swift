import SwiftUI

/// ThreadTop is the top of a thread's list: why the thread could not be read, View more while a page before is left (with
/// why it could not be read, when it failed), and the empty thread.
struct ThreadTop: View {
    let agentId: String
    /// The agent's name, which the empty thread shows.
    let name: String
    let history: ThreadHistory?
    /// Why the newest page could not be read.
    let loadError: String?
    /// True while rows read earlier are held but not drawn yet, which View more brings before it reads a page.
    var held = false
    /// Reads the page before.
    let older: () -> Void

    @Environment(ThreadsStore.self) private var threads

    var body: some View {
        if let loadError {
            ProblemLabel(loadError, font: .callout)
        }
        if held || history?.nextBefore != nil {
            VStack(spacing: Spacing.x1) {
                Button(threads.readingOlder.contains(agentId) ? "Loading…" : "View more", action: older)
                    .buttonStyle(.glass)
                    .font(.subheadline)
                    .foregroundStyle(.inkMuted)
                    .disabled(threads.readingOlder.contains(agentId))
                    .accessibilityIdentifier("thread-view-more")
                if let problem = threads.olderErrors[agentId] {
                    ProblemLabel("Couldn't load earlier history: \(problem)")
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.bottom, Spacing.x2)
        }
        if let history, history.items.isEmpty, loadError == nil {
            VStack(spacing: Spacing.x2) {
                Text(name).font(.headline).foregroundStyle(.ink)
                Text("No messages yet. Say something to get it started.").font(.callout).foregroundStyle(.inkMuted)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 80)
        }
    }
}
