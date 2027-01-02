import SwiftUI

/// A terminal tab in the workspace popover's slot: the live shell (``TerminalScreen``) under the tab's name, attached
/// while the popover shows it and the app is in front, and let go when either ends, which leaves the shell running
/// and gives a wider screen elsewhere its size back. The key row rides the keyboard. What goes wrong is said at the
/// foot, in place: a lost socket says it is reconnecting while the last screen stays, a box that stops answering
/// offers Try again, and a shell that has ended says so and takes no more typing. Opening an unloaded terminal (its
/// shell ended, here or from another device) starts a shell in the folder it was left in; one that ends while it is on
/// show says so and offers Load. The tabs button returns to the list. A pane of a composed tab carries the layout key
/// in the bar, which jumps to another pane.
struct WebTerminalTab: View {
    let store: WebStore
    let tab: WebTab
    /// Shows another tab: a pane of the composed tab this one is in.
    let show: (WebTab) -> Void
    /// Returns to the list of tabs.
    let list: () -> Void

    @State private var session: TerminalSession?
    @State private var handle = TerminalHandle()
    /// The keyboard was up when the box went out of reach, so it comes back with the shell.
    @State private var typing = false
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack {
            Group {
                if let session {
                    if session.phase == .ended && !handle.drawn {
                        ContentUnavailableView { Label(tab.name, systemImage: "terminal") } description: { Text("Shell ended") } actions: {
                            Button("Load", action: load).accessibilityIdentifier("terminal-load")
                        }
                    } else {
                        TerminalScreen(handle: handle, typed: session.send, sized: session.resize)
                            .padding(.horizontal, Spacing.x2)
                            .opacity(session.phase == .live ? 1 : 0.55)
                            .overlay { if session.phase == .connecting { ProgressView() } }
                            .background(Color.bone.ignoresSafeArea())
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .safeAreaInset(edge: .bottom, spacing: 0) { foot }
            .fileLinks()
            .navigationTitle(tab.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(action: list) { Label("Tabs", systemImage: "square.on.square") }.accessibilityIdentifier("web-tabs")
                }
                if let composed = store.composed(holding: tab) {
                    ToolbarItem(placement: .topBarTrailing) { WebPaneKey(composed: composed, current: tab.id, show: show) }
                }
            }
        }
        // A tab keeps its id when its shell is replaced (started again after it ended, or the tab made something else and
        // a terminal again from another device), so the session follows the shell, not only the tab.
        .task(id: [tab.id, tab.terminalId ?? ""]) {
            session?.stop()
            let made = store.terminal(tab)
            made.output = { [handle] in handle.feed($0) }
            session = made
            made.start()
            if tab.isGone { await store.loadTerminal(tab) }
        }
        .onDisappear { session?.stop() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { session?.stop() } else if phase == .active { session?.start() }
        }
        .onChange(of: session?.phase) { _, phase in
            if phase == .ended {
                handle.blur()
            } else if case .unreachable = phase {
                typing = handle.focused
                handle.blur()
            } else if phase == .live, typing {
                typing = false
                handle.focus()
            }
        }
    }

    /// The key row while typing, or what went wrong.
    @ViewBuilder
    private var foot: some View {
        ZStack {
            switch session?.phase {
            case .live where handle.focused: TerminalKeyRow(handle: handle).transition(.opacity)
            case .reconnecting: said("Reconnecting…")
            case .ended where handle.drawn: said("Shell ended", "Load", load)
            case .unreachable: said("Can’t reach the box", "Try again") { session?.start() }
            default: EmptyView()
            }
        }
        .dadiAnimation(Motion.fast, value: session?.phase)
        .dadiAnimation(Motion.fast, value: handle.focused)
    }

    /// Starts a shell again where this one ended.
    private func load() {
        Task { await store.loadTerminal(tab) }
    }

    /// One line on a glass card, with its button when there is something to do.
    private func said(_ words: String, _ button: String? = nil, _ act: @escaping () -> Void = {}) -> some View {
        HStack(spacing: Spacing.x3) {
            Text(words).font(.subheadline).foregroundStyle(Color.ink)
            Spacer(minLength: Spacing.x2)
            if let button { Button(button, action: act).font(.subheadline.weight(.semibold)).foregroundStyle(Color.sageDeep) }
        }
        .padding(.horizontal, Spacing.x5)
        .frame(minHeight: 44)
        .glassEffect(.regular, in: .rect(cornerRadius: Radius.card, style: .continuous))
        .padding(.horizontal, Spacing.x4)
        .padding(.bottom, Spacing.x2)
        .transition(.opacity)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("terminal-state")
    }
}
