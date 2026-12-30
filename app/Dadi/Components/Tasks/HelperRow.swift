import SwiftUI

/// One helper task as a row, the same on the agent sheet and the System page. What tells helpers apart at a glance leads and
/// is never cut: where it is (a browser's page host, a terminal's name), then its state word and how long ago it was active;
/// under it, one line of what it is for (after its owner where the row stands apart from its agent), cut at the end; and the
/// helper's own words when it asked its agent. The front tab's title is left out: the host says where it is. Tapping the row
/// opens the helper's popover, except an asleep task, which is inert.
struct HelperRow: View {
    let task: NasTask
    /// The owning agent's name.
    let owner: String
    /// True where the row stands apart from its agent, as on System.
    var showsOwner = false
    /// Reads the tasks again, after the owner paused, resumed or stopped this one.
    let changed: () async -> Void

    @State private var acting = false

    /// The helpers a list shows from `tasks`, as Thaali lists them: the working, paused or asking ones while any is, else the
    /// idle ones; never the asleep or stopped ones, and no toggle to show them.
    nonisolated static func listed(_ tasks: [NasTask]) -> [NasTask] {
        let active = tasks.filter { ["working", "paused", "asking"].contains($0.status) }
        return active.isEmpty ? tasks.filter { $0.status == "idle" } : active
    }

    /// A helper group's summary: how many are active while any is, else how many are idle; nil when none is listed.
    nonisolated static func summary(_ tasks: [NasTask]) -> String? {
        let listed = listed(tasks)
        guard !listed.isEmpty else { return nil }
        let active = listed.filter { $0.status != "idle" }.count
        return active > 0 ? "\(active) active" : "\(listed.count) idle"
    }

    /// Whether a task with `status` opens its card; an asleep task is inert.
    nonisolated static func opens(_ status: String) -> Bool { status != "asleep" }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if Self.opens(task.status) {
                Button { acting = true } label: { head }
                    .buttonStyle(.plain)
                    .accessibilityHint("Opens the helper")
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

    /// Where a helper is, as its row and popover lead with it: a browser's page host (no "www."), else its task name.
    nonisolated static func place(of task: NasTask) -> String {
        if let url = task.activeUrl.flatMap(URL.init(string:)), let host = url.host(), !host.isEmpty {
            return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        }
        return task.route
    }

    private var head: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.x2) {
                Image(systemName: task.kind == "browser" ? "globe" : "terminal")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(task.status == "asking" ? Color.tideText : .inkMuted)
                Text(Self.place(of: task))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.ink)
                    .lineLimit(1)
                    .layoutPriority(3)
                Spacer(minLength: Spacing.x1)
                TaskStateWord(status: task.status).fixedSize().layoutPriority(2)
                TimelineView(.everyMinute) { context in
                    let age = RelativeAge.text(task.lastActivity, now: context.date)
                    Text(age).font(.meta).foregroundStyle(.inkFaint).lineLimit(1).fixedSize().spokenAges(age)
                }
                .layoutPriority(2)
            }
            Text(showsOwner ? "\(owner) · \(task.purpose)" : task.purpose)
                .font(.subtext)
                .foregroundStyle(.inkMuted)
                .lineLimit(1)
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
