import SwiftUI

/// The thread's one menu button, the system's glass ellipsis at the bar's trailing edge: the agent's sheet, search in the
/// thread, a jump to the first unread message while there is one, and Stop while the agent works.
struct ThreadMenu: View {
    /// Opens the agent's sheet.
    let details: () -> Void
    /// Opens the thread's search field.
    let search: () -> Void
    /// Scrolls to the first message that was unread when the thread opened; nil when none was.
    let firstUnread: (() -> Void)?
    /// Asks to stop the agent; nil unless it is working.
    let stop: (() -> Void)?

    var body: some View {
        Menu {
            Button(action: details) { Label("Open agent sheet", systemImage: "person.crop.square") }
            Button(action: search) { Label("Search in thread", systemImage: "magnifyingglass") }
            if let firstUnread {
                Button(action: firstUnread) { Label("Jump to first unread", systemImage: "arrow.up.to.line") }
            }
            if let stop {
                Divider()
                Button(role: .destructive, action: stop) { Label("Stop agent", systemImage: "stop.circle") }
            }
        } label: {
            Image(systemName: "ellipsis")
        }
        .accessibilityLabel("Thread menu")
        .accessibilityIdentifier("thread-menu")
    }
}
