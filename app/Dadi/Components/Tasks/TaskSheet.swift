import SwiftUI

/// The popover of a helper task, watch only, in the agent sheet's language: its kind's glyph beside where it is (the page's
/// address, or the terminal's name) centred in line, with its purpose in full under them; then its live view (the browser
/// edge to edge as its own card, a window bar with the active tab's address over the page at 16:9, or the terminal's last lines following the end in a fixed-height
/// pane, or a calm line when there is nothing live, so nothing jumps as a stream starts or stops); its facts (state, agent,
/// task, page, when it last did anything); then Pause or Resume and Stop task, which asks first. There is no takeover on Khisso: no input reaches the browser or terminal.
struct TaskSheet: View {
    /// The owning agent's name.
    let owner: String
    /// Reads the tasks again after the task was paused, resumed or stopped.
    let changed: () async -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(AgentsStore.self) private var agents
    @Environment(SystemStore.self) private var system
    @State private var task: NasTask
    @State private var actionProblem: String?
    @State private var readProblem: String?
    @State private var busy = false
    @State private var confirmingStop = false

    private static let refresh: Duration = .seconds(2)
    private static let terminalLines = 400
    /// The terminal pane's fixed height.
    private static let paneHeight: CGFloat = 300

    init(task: NasTask, owner: String, changed: @escaping () async -> Void) {
        self.owner = owner
        self.changed = changed
        _task = State(initialValue: task)
    }

    private var problem: String? { actionProblem ?? readProblem }

    /// What the header leads with: the page's address without its scheme, else the helper's place (a terminal's name).
    private var title: String {
        task.activeUrl.map(BrowserWindow.pageAddress).flatMap { $0.isEmpty ? nil : $0 } ?? HelperRow.place(of: task)
    }

    /// The facts a helper's popover lists, in order: whose it is, which task, the page in front, and when it last did
    /// anything. Only the true ones.
    static func facts(of task: NasTask, owner: String) -> [(label: String, value: String)] {
        var rows = [("Agent", owner), ("Task", task.route)]
        if let url = task.activeUrl, !url.isEmpty { rows.append(("Page", BrowserWindow.pageAddress(url))) }
        rows.append(("Last active", RelativeAge.text(task.lastActivity, now: .now)))
        return rows
    }

    /// The one situation line: the task's state in words, toned as the rows' state words are.
    static func situation(of task: NasTask, owner: String) -> (tone: SituationTone, text: String) {
        switch task.status {
        case "working": (.live, "Working")
        case "paused": (.wait, "Paused")
        case "asking": (.wait, "Waiting on \(owner)")
        case "stopped": (.late, "Stopped")
        default: (.rest, task.status.capitalized)
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.x3) {
                PopoverHeader(symbol: task.kind == "browser" ? "globe" : "terminal", title: title, oneLine: true, description: task.purpose)
                live
                VStack(alignment: .leading, spacing: 0) {
                    PopoverFact(label: "State") { Text(Self.situation(of: task, owner: owner).text) }
                    ForEach(Self.facts(of: task, owner: owner), id: \.label) { row in
                        PopoverFact(label: row.label) {
                            Text(row.value).truncationMode(row.label == "Page" ? .middle : .tail).spokenAges(row.value)
                        }
                    }
                }
                if task.stoppable { actions }
                if let problem { ProblemLabel(problem) }
            }
            .padding(.horizontal, Spacing.x5)
            .padding(.top, Spacing.x6)
            .padding(.bottom, Spacing.x6)
            .popoverContent()
        }
        .scrollBounceBehavior(.basedOnSize)
        .task { await follow() }
        .confirmationDialog("Stop this task?", isPresented: $confirmingStop, titleVisibility: .visible) {
            Button("Stop task", role: .destructive) { stop() }
            Button("Keep", role: .cancel) {}
        } message: {
            Text("Ends the task for good; its agent is told.")
        }
    }

    /// A browser run is interrupted; a terminal gets Pause or Resume beside Stop task, as glass buttons that stack at
    /// accessibility sizes.
    @ViewBuilder
    private var actions: some View {
        if task.kind == "browser" {
            interruptButton.controlSize(.large).disabled(busy)
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Spacing.x2) { pauseButton; stopButton }
                VStack(spacing: Spacing.x2) { pauseButton; stopButton }
            }
            .controlSize(.large)
            .disabled(busy)
        }
    }

    /// Stops the helper after the action it is in; its agent hears it was interrupted.
    private var interruptButton: some View {
        Button { change { try await system.interrupt(task) } } label: {
            Label("Interrupt", systemImage: "hand.raised.fill").fontWeight(.semibold).foregroundStyle(Color.lateInk).frame(maxWidth: .infinity)
        }
        .buttonStyle(.glass)
    }

    private var pauseButton: some View {
        Button {
            if task.status == "paused" {
                change { try await system.resume(task, note: nil) }
            } else {
                change { try await system.pause(task) }
            }
        } label: {
            Label(task.status == "paused" ? "Resume" : "Pause", systemImage: task.status == "paused" ? "play.fill" : "pause.fill")
                .fontWeight(.semibold)
                .foregroundStyle(.ink)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.glass)
    }

    private var stopButton: some View {
        Button(role: .destructive) { confirmingStop = true } label: {
            Label("Stop task", systemImage: "power").fontWeight(.semibold).foregroundStyle(Color.lateInk).frame(maxWidth: .infinity)
        }
        .buttonStyle(.glass)
    }

    /// The live view, watch only: the browser at 16:9 in its window frame, the terminal's tail in a fixed pane, or a quiet line
    /// when the task has nothing live.
    @ViewBuilder
    private var live: some View {
        if task.live, task.kind == "browser", let tab = task.tab {
            BrowserWindow(tab: tab, address: task.activeUrl, radius: Radius.control, outlined: false)
                .overlay { RoundedRectangle(cornerRadius: Radius.control, style: .continuous).strokeBorder(Color.rule, lineWidth: 0.5) }
        } else if task.live, let resource = task.resource {
            PopoverCard {
                ScrollView {
                    TaskTerminal(terminalId: resource, lines: Self.terminalLines, fontSize: 12)
                }
                .defaultScrollAnchor(.bottom)
                .defaultScrollAnchor(.bottom, for: .sizeChanges)
                // Output shorter than the pane starts at its top; only a longer one rests on its last line.
                .defaultScrollAnchor(.top, for: .alignment)
                .frame(height: Self.paneHeight)
                .padding(.vertical, Spacing.x3)
                .accessibilityLabel("Terminal output")
            }
        } else {
            PopoverCard {
                Text(task.status == "stopped" ? "The task has stopped; there is nothing live to show." : "Nothing live to show right now.")
                    .font(.footnote)
                    .foregroundStyle(.inkMuted)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, minHeight: 120)
            }
        }
    }

    /// Reads the task again every `refresh`, so its state and the page in front stay current.
    private func follow() async {
        while !Task.isCancelled {
            do {
                try await Task.sleep(for: Self.refresh)
                guard let fresh = try await system.fetchTasks().first(where: { $0.id == task.id }) else {
                    readProblem = "The task is no longer on the box."
                    continue
                }
                task = fresh
                readProblem = nil
            } catch is CancellationError {
                return
            } catch {
                readProblem = "The task could not be read: \(error.localizedDescription)"
            }
        }
    }

    /// Runs a pause or resume, shows the task as Nas answers, and reads the tasks again.
    private func change(_ action: @escaping () async throws -> NasTask) {
        busy = true
        Task {
            defer { busy = false }
            do {
                task = try await action()
                actionProblem = nil
                await changed()
            } catch {
                actionProblem = "The task did not change: \(error.localizedDescription)"
            }
        }
    }

    /// Halts the task through Hath, which kills it and tells its agent, then closes the card.
    private func stop() {
        busy = true
        Task {
            defer { busy = false }
            do {
                try await agents.haltSession(agentId: task.owner, taskId: task.id)
                await changed()
                dismiss()
            } catch is CancellationError {
                return
            } catch {
                actionProblem = "The task did not stop: \(Self.haltSentence(error))"
            }
        }
    }
}

extension View {
    /// Presents the popover of `task` over this view.
    func taskSheet(isPresented: Binding<Bool>, task: NasTask, owner: String, changed: @escaping () async -> Void) -> some View {
        sheet(isPresented: isPresented) {
            TaskSheet(task: task, owner: owner, changed: changed).popoverPresentation()
        }
    }
}

extension TaskSheet {
    /// The plain sentence for a halt that Hath refused, by its error code or status; Hath's own words for any other.
    static func haltSentence(_ error: Error) -> String {
        guard let service = error as? ServiceError else { return error.localizedDescription }
        switch (service.type, service.status) {
        case ("task_not_found", _): return "That task no longer exists."
        case ("task_conflict", _): return "The task changed while stopping it; try again."
        case (_, 502): return "Nas did not answer, so the task was not stopped."
        default: return service.message
        }
    }
}
