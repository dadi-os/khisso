import SwiftUI

/// An agent's tab on the box, watched live. While a helper works on it, what it was asked and Interrupt (it stops after the action
/// it is in; its agent hears "interrupted by Ankur"). Take over lets Ankur tap, scroll and type into the page, for a captcha or a
/// code; any input restarts the tab's hour. A tab that has gone says so.
struct WebAgentTab: View {
    let store: WebStore
    let tabId: String

    @State private var takingOver = false
    @State private var confirming = false
    @State private var typed = ""
    @State private var problem: String?
    @State private var seq = 0

    private var tab: WebTab? { store.tree?.tabs.first { $0.id == tabId } }

    /// A page being driven by hand is watched at a sharper profile than one only watched.
    private static let handling = StreamProfile(fps: 15, width: 1280, kbps: 2500)

    var body: some View {
        Group {
            if let tab {
                VStack(spacing: Spacing.x3) {
                    BrowserView(tab: tab.id, profile: takingOver ? Self.handling : .watch, cornerRadius: Radius.card)
                        .overlay { if takingOver { touch(tab) } }
                    details(tab)
                    controls(tab)
                    if let problem { ProblemLabel(problem) }
                    Spacer(minLength: 0)
                }
                .padding(Spacing.x4)
            } else {
                ContentUnavailableView("This tab closed", systemImage: "globe", description: Text("An agent's tab closes an hour after its last use."))
            }
        }
        .navigationTitle(tab?.domain ?? "Tab")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Interrupt the helper?", isPresented: $confirming, titleVisibility: .visible) {
            Button("Interrupt", role: .destructive) {
                guard let driving = tab?.driving else { return }
                Task { problem = await store.interrupt(driving) }
            }
            Button("Keep going", role: .cancel) {}
        } message: {
            Text("It stops after the action it is in, and its agent is told you interrupted it.")
        }
        .onChange(of: tab?.driving == nil) { _, free in if !free { takingOver = false } }
    }

    private func details(_ tab: WebTab) -> some View {
        VStack(alignment: .leading, spacing: Spacing.x1) {
            Text(tab.heading).font(.subheadline.weight(.semibold)).lineLimit(1)
            if let driving = tab.driving {
                Text(driving.instruction).font(.subtext).foregroundStyle(Color.sageText).lineLimit(3)
            } else if let expires = tab.expiresAt {
                Text("Closes \(RelativeAge.text(expires, now: .now))").font(.subtext).foregroundStyle(Color.inkMuted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func controls(_ tab: WebTab) -> some View {
        VStack(spacing: Spacing.x3) {
            HStack(spacing: Spacing.x2) {
                if tab.driving != nil {
                    Button { confirming = true } label: {
                        Label("Interrupt", systemImage: "hand.raised.fill").fontWeight(.semibold).foregroundStyle(Color.lateInk).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glass)
                }
                Button { takingOver.toggle() } label: {
                    Label(takingOver ? "Release" : "Take over", systemImage: takingOver ? "hand.raised.slash" : "hand.tap").fontWeight(.semibold).foregroundStyle(Color.ink).frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)
                .disabled(tab.driving != nil)
            }
            .controlSize(.large)
            if takingOver {
                HStack(spacing: Spacing.x2) {
                    TextField("Type into the page", text: $typed)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(Spacing.x3)
                        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: Radius.control, style: .continuous))
                        .onSubmit { type(into: tab, enter: true) }
                    Button("Send") { type(into: tab, enter: false) }.buttonStyle(.glass).disabled(typed.isEmpty)
                }
            }
        }
    }

    /// The page's surface while taken over: a tap clicks there, a drag scrolls.
    private func touch(_ tab: WebTab) -> some View {
        GeometryReader { geometry in
            Color.clear
                .contentShape(.rect)
                .gesture(DragGesture(minimumDistance: 0).onEnded { drag in
                    let size = geometry.size
                    let x = min(max(drag.location.x / size.width, 0), 1), y = min(max(drag.location.y / size.height, 0), 1)
                    if abs(drag.translation.height) < 10 && abs(drag.translation.width) < 10 {
                        send(tab, [event("down", x: x, y: y, button: "left", buttons: 1, clicks: 1), event("up", x: x, y: y, button: "left", clicks: 1)])
                    } else {
                        send(tab, [event("wheel", x: x, y: y, button: "none", delta: -drag.translation.height * 3)])
                    }
                })
        }
    }

    private func event(_ kind: String, x: Double? = nil, y: Double? = nil, button: String? = nil, buttons: Int? = nil, clicks: Int? = nil, delta: Double? = nil) -> WebInputEvent {
        seq += 1
        return WebInputEvent(t: kind, seq: seq, ts: Date.now.timeIntervalSince1970 * 1000, x: x, y: y, button: button, buttons: buttons, clickCount: clicks, deltaY: delta)
    }

    private func type(into tab: WebTab, enter: Bool) {
        var events: [WebInputEvent] = []
        if !typed.isEmpty { events.append(event("text")) ; events[0].text = typed }
        if enter {
            var down = event("key_down"), up = event("key_up")
            (down.key, down.code, down.keyCode, down.text) = ("Enter", "Enter", 13, "\r")
            (up.key, up.code, up.keyCode) = ("Enter", "Enter", 13)
            events += [down, up]
        }
        typed = ""
        send(tab, events)
    }

    private func send(_ tab: WebTab, _ events: [WebInputEvent]) {
        Task {
            do {
                try await store.send(events, to: tab.id)
                problem = nil
            } catch {
                problem = "The page did not take that: \(error.localizedDescription)"
            }
        }
    }
}
