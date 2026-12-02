import SwiftUI

/// The agent's newest live browser and newest live terminal floating over the top of its open thread, a true overlay: the
/// previews span the thread's width (side by side when both are live), 16:9, on a soft shadow with no plate behind them, and
/// take no layout space, so the messages never move when one appears, goes or changes size (they pass under it). Only the
/// cards take touches; tapping one opens its card. Shown only while the app is forward and a live task exists; the tasks are read again on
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
        VStack(alignment: .leading, spacing: Spacing.x2) {
            if scenePhase == .active, !pins.isEmpty {
                HStack(spacing: Spacing.x2) {
                    if let browser = pins.browser { PinCard(task: browser, owner: owner) { await load() } }
                    if let terminal = pins.terminal { PinCard(task: terminal, owner: owner) { await load() } }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if let problem {
                ProblemLabel("Helper tasks could not be read: \(problem)")
                    .padding(.horizontal, Spacing.x3)
                    .padding(.vertical, Spacing.x2)
                    .background(.boneRaised, in: .rect(cornerRadius: Radius.chip, style: .continuous))
            }
        }
        .padding(.horizontal, Spacing.x4)
        .padding(.top, Spacing.x2)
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

/// One pin, 16:9 at the width it is given: a browser drawn as a window (three dots, an address pill showing the active tab's
/// address, then the live page) or a terminal (its address, then its last lines). Only active tasks are pinned, so the card
/// carries no status. The whole card is the button that opens the task card; holding it lifts it with Open and Copy address.
private struct PinCard: View {
    let task: NasTask
    let owner: String
    let changed: () async -> Void

    @State private var acting = false

    var body: some View {
        Button { acting = true } label: {
            preview
        }
        .buttonStyle(.plain)
        .aspectRatio(16 / 9, contentMode: .fit)
        .shadow(color: .black.opacity(0.14), radius: 14, y: 6)
        .accessibilityLabel(task.kind == "browser" ? "Open the browser" : "Open the terminal")
        .contentShape(.contextMenuPreview, .rect(cornerRadius: Radius.card, style: .continuous))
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
            BrowserWindow(browserId: id, address: task.activeUrl, compact: true, radius: Radius.card)
        } else if let resource = task.resource {
            VStack(spacing: 0) {
                HStack(spacing: Spacing.x1) {
                    Image(systemName: "terminal").font(.caption2).foregroundStyle(.inkMuted)
                    Text("\(task.route) \u{00B7} \(resource)").font(.caption2.monospaced()).foregroundStyle(.inkMuted).lineLimit(1)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, Spacing.x2)
                .frame(height: 26)
                TaskTerminal(terminalId: resource, lines: 12, fontSize: 8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .clipped()
            }
            .background(.boneRaised, in: .rect(cornerRadius: Radius.card, style: .continuous))
            .clipShape(.rect(cornerRadius: Radius.card, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(Color.sageLine.opacity(0.7), lineWidth: 1) }
        }
    }
}
