import SwiftUI

/// The strip above an open agent thread: the agent's newest live browser and newest live terminal as live previews spanning
/// the thread's width (side by side when both are live; at most 360 pt each in landscape), each floating on its own with the
/// popover card's radius and a soft shadow, no plate behind them, a browser in a window with its active tab's address, a terminal's last lines. Tapping one
/// opens its card. Shown only while the app is forward and a live task exists; the tasks are read again on
/// every Nas change and, while a browser is live, every two seconds, since the page in front changes with no
/// event announcing it. Leaving the thread closes the streams.
struct HostPin: View {
    let agentId: String
    /// The agent's name.
    let owner: String

    @State private var pins = PinnedTasks(of: [])
    @State private var problem: String?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(SystemStore.self) private var system

    private static let poll: Duration = .seconds(2)

    private struct Reload: Hashable {
        let changes: Int
        let forward: Bool
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.x1) {
            if scenePhase == .active, !pins.isEmpty {
                HStack(spacing: Spacing.x2) {
                    if let browser = pins.browser { PinCard(task: browser, owner: owner) { await load() } }
                    if let terminal = pins.terminal { PinCard(task: terminal, owner: owner) { await load() } }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if let problem {
                ProblemLabel("Helper tasks could not be read: \(problem)")
            }
        }
        .padding(.horizontal, Spacing.x4)
        .padding(.top, pins.isEmpty && problem == nil ? 0 : Spacing.x2)
        .padding(.bottom, pins.isEmpty && problem == nil ? 0 : Spacing.x2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(Motion.settle, value: pins)
        .task(id: Reload(changes: system.changes, forward: scenePhase == .active)) { await follow() }
    }

    /// Reads the tasks now, and again every `poll` while a browser is live.
    private func follow() async {
        guard scenePhase == .active else { return }
        while !Task.isCancelled {
            await load()
            guard pins.browser != nil else { return }
            do { try await Task.sleep(for: Self.poll) } catch { return }
        }
    }

    private func load() async {
        do {
            pins = PinnedTasks(of: try await system.fetchTasks().filter { $0.owner == agentId })
            problem = nil
        } catch is CancellationError {
            return
        } catch {
            problem = error.localizedDescription
        }
    }
}

/// One pin: a browser drawn as a window (three dots, an address pill showing the active tab's address, then
/// the live page) or a terminal (its address, then its last lines). Only active tasks are pinned, so the card
/// carries no status. The whole card is the button that opens the task card; holding it lifts it with Open and Copy address.
private struct PinCard: View {
    let task: NasTask
    let owner: String
    let changed: () async -> Void

    @State private var acting = false

    /// The most a pin spans in landscape, where the thread's full width at 16:9 would fill the screen.
    private static let landscapeWidth: CGFloat = 360
    @Environment(\.landscape) private var landscape

    var body: some View {
        Button { acting = true } label: {
            preview
        }
        .buttonStyle(.plain)
        .frame(maxWidth: landscape ? Self.landscapeWidth : .infinity)
        .accessibilityLabel(task.kind == "browser" ? "Open the browser" : "Open the terminal")
        .contentShape(.contextMenuPreview, .rect(cornerRadius: Radius.control, style: .continuous))
        .contextMenu {
            Button { acting = true } label: { Label(task.kind == "browser" ? "Open browser" : "Open terminal", systemImage: "rectangle.portrait.and.arrow.forward") }
            if let address = task.activeUrl {
                Button { UIPasteboard.general.string = address } label: { Label("Copy address", systemImage: "link") }
            }
        }
        .taskSheet(isPresented: $acting, task: task, owner: owner, changed: changed)
    }

    @ViewBuilder
    private var preview: some View {
        if task.kind == "browser", let resource = task.resource, let id = Int(resource) {
            BrowserWindow(browserId: id, address: task.activeUrl, radius: Radius.control)
                .shadow(color: .black.opacity(0.12), radius: 6, y: 2)
        } else if let resource = task.resource {
            VStack(spacing: 0) {
                HStack(spacing: Spacing.x1) {
                    Image(systemName: "terminal").font(.caption2).foregroundStyle(.inkMuted)
                    Text("\(task.route) \u{00B7} \(resource)").font(.caption2.monospaced()).foregroundStyle(.inkMuted).lineLimit(1)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, Spacing.x2)
                .frame(height: 26)
                Color.clear
                    .aspectRatio(16.0 / 9.0, contentMode: .fit)
                    .overlay(alignment: .bottom) { TaskTerminal(terminalId: resource, lines: 12, fontSize: 9) }
                    .clipped()
            }
            .background(.boneRaised, in: .rect(cornerRadius: Radius.control, style: .continuous))
            .clipShape(.rect(cornerRadius: Radius.control, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: Radius.control, style: .continuous).strokeBorder(Color.sageLine.opacity(0.7), lineWidth: 1) }
            .shadow(color: .black.opacity(0.12), radius: 6, y: 2)
        }
    }
}
