import SwiftUI

/// One helper task as a row, the same on the agent sheet and the System page and laid out as in Thaali: its
/// id, the owner where the row stands apart from its agent, a state capsule, what it is for and where it is
/// now, and under it the helper's own words when it asked its agent. Tapping the row opens the task card, except an asleep task, which is inert.
struct TaskRow: View {
    let task: NasTask
    /// The owning agent's name.
    let owner: String
    /// True where the row stands apart from its agent, as on System.
    var showsOwner = false
    /// Reads the tasks again, after Ankur paused, resumed or stopped this one.
    let changed: () async -> Void

    @State private var acting = false

    /// Whether a task with `status` opens its card; an asleep task is inert.
    nonisolated static func opens(_ status: String) -> Bool { status != "asleep" }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if Self.opens(task.status) {
                Button { acting = true } label: { head }
                    .buttonStyle(.plain)
                    .accessibilityHint("Opens the task")
            } else {
                head
                    .opacity(0.55)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(task.route), \(task.purpose), asleep, not available")
            }
            note
        }
        .taskSheet(isPresented: $acting, task: task, owner: owner, changed: changed)
    }

    private var head: some View {
        VStack(alignment: .leading, spacing: Spacing.x1) {
            HStack(spacing: Spacing.x2) {
                Image(systemName: task.kind == "browser" ? "globe" : "terminal")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(task.status == "asking" ? Color.tideText : .inkMuted)
                if showsOwner {
                    Text(task.route).font(.footnote.monospaced().weight(.medium)).foregroundStyle(.ink).lineLimit(1).layoutPriority(1)
                } else {
                    Text(task.kind.capitalized).font(.footnote.weight(.semibold)).foregroundStyle(.ink).lineLimit(1).layoutPriority(1)
                }
                if showsOwner { Text(owner).font(.footnote).foregroundStyle(.inkMuted).lineLimit(1).truncationMode(.tail) }
                Spacer(minLength: 4)
                TaskStateWord(status: task.status).layoutPriority(2)
                TimelineView(.everyMinute) { context in
                    let age = RelativeAge.text(task.lastActivity, now: context.date)
                    Text(age).font(.caption2).foregroundStyle(.inkFaint).lineLimit(1).spokenAges(age)
                }
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(task.purpose).font(.subheadline).foregroundStyle(.ink).lineLimit(2).multilineTextAlignment(.leading)
                if task.status != "asleep", task.status != "asking" {
                    Text(task.state).font(.caption.monospaced()).foregroundStyle(.inkMuted).lineLimit(1)
                }
            }
            .padding(.leading, Spacing.x6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, Spacing.x2)
        .contentShape(.rect)
    }

    /// What a task waiting on its agent says under its row.
    @ViewBuilder
    private var note: some View {
        if task.status == "asking" {
            VStack(alignment: .leading, spacing: 3) {
                Text("Asked \(owner)").font(.caption.weight(.semibold)).foregroundStyle(.tideText)
                Text(task.state).font(.footnote).foregroundStyle(.ink).lineLimit(3)
            }
            .padding(.horizontal, Spacing.x3)
            .padding(.vertical, Spacing.x2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.tide.opacity(0.1), in: .rect(cornerRadius: Radius.chip, style: .continuous))
            .padding(.leading, Spacing.x6)
            .padding(.bottom, Spacing.x2)
        }
    }
}

/// A task's state as plain type with a dot: working in sage, paused and waiting in tide, stopped in the late tone,
/// idle and asleep quiet.
struct TaskStateWord: View {
    let status: String

    var body: some View {
        HStack(spacing: Spacing.x1) {
            Circle().fill(dot).frame(width: 6, height: 6)
            Text(label).font(.caption.weight(.medium))
        }
        .foregroundStyle(status == "stopped" ? Color.lateInk : .inkMuted)
        .accessibilityElement(children: .combine)
    }

    /// An `asking` task is waiting on its agent; the rest say what Nas says.
    private var label: String { status == "asking" ? "waiting" : status }

    private var dot: Color {
        switch status {
        case "working": .sage
        case "paused", "asking": .tide
        case "stopped": .lateInk
        default: .inkFaint.opacity(0.7)
        }
    }
}

/// The tail of a Nas terminal, read again every `poll` while shown and the app is forward.
struct TaskTerminal: View {
    let terminalId: String
    /// Lines read from the pane.
    let lines: Int
    let fontSize: CGFloat
    var poll: Duration = .seconds(1)

    @State private var output: String?
    @State private var problem: String?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(SystemStore.self) private var system

    private struct ReadKey: Hashable {
        let terminalId: String
        let poll: Duration
        let forward: Bool
    }

    var body: some View {
        Group {
            if let problem {
                ProblemLabel(problem)
            } else if let output {
                Text(output)
                    .font(.fitted(fontSize, design: .monospaced))
                    .foregroundStyle(.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(Spacing.x2)
                    .background(.sage.opacity(0.08), in: .rect(cornerRadius: Radius.chip))
            } else {
                ProgressView().controlSize(.small)
            }
        }
        .task(id: ReadKey(terminalId: terminalId, poll: poll, forward: scenePhase == .active)) {
            guard scenePhase == .active else { return }
            while !Task.isCancelled {
                do {
                    output = try await system.terminalCapture(terminalId, lines: lines)
                    problem = nil
                } catch is CancellationError {
                    return
                } catch {
                    problem = error.localizedDescription
                }
                do { try await Task.sleep(for: poll) } catch { return }
            }
        }
    }
}
