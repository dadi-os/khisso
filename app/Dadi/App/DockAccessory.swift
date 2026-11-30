import SwiftUI

/// What the tab bar's bottom accessory holds. The dock (tab bar and accessory) is always there, on every screen, threads
/// included, so it never pops in or out; only its content changes with the context, cross-fading in 0.3 s: on a tab root it is
/// Talk to Dadi's bar (a tap opens the router composer over the page), in a thread it is that thread's bar, "Message <agent>…"
/// or the start of its draft (a tap opens the thread's floating composer over the keyboard, as Talk to Dadi's does). Its content
/// reports where it is (DockStage) so a composer can come out of it and land back on it, and stays faint (0.35) while one is
/// out, the slot it left.
struct DockAccessory: View {
    let router: RouterDock
    /// True while any router run is in flight.
    let active: Bool
    /// False while dadi is out of reach.
    let online: Bool
    /// The open thread's agent, its name and its draft; nil on a tab root.
    let thread: (id: String, name: String, draft: ThreadDraft)?
    /// Where the bar's content is measured into, and whether a composer stands in for it (its content then fades).
    let stage: DockStage

    var body: some View {
        ZStack {
            if let thread {
                ThreadDockBar(name: thread.name, draft: thread.draft, online: online)
                    .id(thread.id)
                    .transition(.opacity)
            } else {
                RouterDockBar(dock: router, active: active, online: online)
                    .transition(.opacity)
            }
        }
        .animation(.smooth(duration: 0.3), value: thread?.id)
        .opacity(stage.covering ? 0.35 : 1)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { stage.bar = $0 }
        .onDisappear { stage.bar = nil }
    }
}
