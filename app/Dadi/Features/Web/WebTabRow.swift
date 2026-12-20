import SwiftUI

/// One tab in the workspace popover's list: its icon, its title, the host below it, and when an unpinned tab goes. A page loaded on
/// this phone shows the site's icon and an ink title; an unloaded pointer shows only the letter tile and a muted title (one
/// signal, no dot); the tab being viewed is washed in sage. A helper's tab says what the helper is
/// doing and wears the working mark while it does.
struct WebTabRow: View, Equatable {
    let tab: WebTab
    /// Whether the page is loaded on this phone this run; false is an unloaded pointer.
    var lit = false
    /// Whether this is the tab last viewed in the popover.
    var active = false
    let icon: () async -> Data?

    /// Rows are equal when what they draw is: the tab, whether it is loaded and whether it is the open one (the icon reader is not
    /// compared), so a tick of the tree that changes other tabs leaves this row alone.
    nonisolated static func == (a: WebTabRow, b: WebTabRow) -> Bool { a.tab == b.tab && a.lit == b.lit && a.active == b.active }

    var body: some View {
        HStack(spacing: Spacing.x3) {
            WebFavicon(name: tab.heading, loaded: lit || tab.place == .box, key: tab.faviconUrl, load: icon)
                .overlay(alignment: .bottomTrailing) {
                    if tab.driving != nil { WorkingMark(waiting: false, scale: 0.6).offset(x: Spacing.x1, y: Spacing.x1) }
                }
            VStack(alignment: .leading, spacing: 1) {
                Text(tab.heading).font(.subheadline.weight(.semibold)).foregroundStyle(lit || tab.place == .box ? Color.ink : Color.inkMuted).lineLimit(1)
                if let line = subline {
                    Text(line).font(.subtext).foregroundStyle(tab.driving == nil ? Color.inkMuted : .sageText).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, Spacing.x3)
        .padding(.horizontal, Spacing.x4)
        .background(active ? Color.sage.opacity(0.14) : .clear)
        .dadiAnimation(Motion.settle, value: lit)
        .dadiAnimation(Motion.fast, value: active)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityValue([tab.place == .local && !lit ? "Not loaded" : "", active ? "Open" : ""].filter { !$0.isEmpty }.joined(separator: ", "))
    }

    /// The second line: what the helper is doing, else the host, then when the tab goes.
    private var subline: String? {
        if let driving = tab.driving { return driving.instruction }
        let host = tab.domain
        let goes = tab.expiresAt.map { "Expires \(RelativeAge.text($0, now: .now))" }
        return [host, goes].compactMap { $0 }.joined(separator: " \u{00B7} ").nilIfEmpty
    }
}

private extension String {
    /// Nil when empty.
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
