import SwiftUI

/// One tab in the workspace popover's list, of any kind: its glyph, its name (what it shows: a page's site, a file tab's
/// place, a terminal's command or folder) and under it the page's own title, the folder the place is in or where the shell
/// is, then when an unpinned tab goes. A page loaded on this phone shows the site's icon and an ink name; an unloaded
/// pointer shows only the letter tile and a muted name (one signal, no dot); the tab being viewed is washed in sage. A
/// helper's tab says what the helper is doing and wears the working mark while it does.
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

    /// Whether the name is drawn in ink: a page that is loaded or on the box, a file tab, a terminal whose shell runs.
    private var present: Bool { tab.isWeb ? lit || tab.place == .box : !tab.isGone && !tab.isNew }

    /// Whether the tab is said to be Unloaded: a page of this phone with no page lit, a terminal whose shell has ended.
    private var unloaded: Bool { tab.isWeb ? tab.place == .local && !lit : tab.isTerminal && tab.isGone }

    var body: some View {
        HStack(spacing: Spacing.x3) {
            glyph
                .overlay(alignment: .bottomTrailing) {
                    if tab.driving != nil { WorkingMark(waiting: false, scale: 0.6).offset(x: Spacing.x1, y: Spacing.x1) }
                }
            VStack(alignment: .leading, spacing: 1) {
                Text(tab.name).font(.subheadline.weight(.semibold)).foregroundStyle(present ? Color.ink : Color.inkMuted).lineLimit(1).truncationMode(.middle)
                if let line = subline {
                    Text(line).font(.subtext).foregroundStyle(tab.driving == nil ? Color.inkMuted : .sageText).lineLimit(1).truncationMode(tab.isWeb ? .tail : .middle)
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
        .accessibilityValue([unloaded ? "Unloaded" : "", active ? "Open" : ""].filter { !$0.isEmpty }.joined(separator: ", "))
    }

    /// A page's letter tile or site icon; any other kind's own symbol on the same tile.
    @ViewBuilder
    private var glyph: some View {
        if tab.isWeb {
            WebFavicon(name: tab.name, loaded: lit || tab.place == .box, key: tab.faviconUrl, load: icon)
        } else {
            Image(systemName: TabLink.symbol(of: tab))
                .font(.subheadline.weight(.medium))
                .foregroundStyle(present ? Color.sageDeep : Color.inkMuted)
                .frame(width: 32, height: 32)
                .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: Radius.chip, style: .continuous))
        }
    }

    /// The second line: what the helper is doing, else what stands under the name, then when the tab goes.
    private var subline: String? {
        if let driving = tab.driving { return driving.instruction }
        let goes = tab.expiresAt.map { "Expires \(RelativeAge.text($0, now: .now))" }
        let line = [tab.detail, goes].compactMap { $0 }.joined(separator: " \u{00B7} ")
        return line.isEmpty ? nil : line
    }
}
