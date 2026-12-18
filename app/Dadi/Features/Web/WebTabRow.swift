import SwiftUI

/// One tab in the Browser page's lists: its icon, its title, the host below it, and when an unpinned tab goes. A helper's tab
/// says what the helper is doing and wears the working mark while it does.
struct WebTabRow: View {
    let tab: WebTab
    let icon: () async -> Data?

    var body: some View {
        HStack(spacing: Spacing.x3) {
            WebFavicon(name: tab.heading, load: icon)
                .overlay(alignment: .bottomTrailing) {
                    if tab.driving != nil { WorkingMark(waiting: false, scale: 0.6).offset(x: Spacing.x1, y: Spacing.x1) }
                }
            VStack(alignment: .leading, spacing: 1) {
                Text(tab.heading).font(.subheadline.weight(.semibold)).foregroundStyle(Color.ink).lineLimit(1)
                if let line = subline {
                    Text(line).font(.subtext).foregroundStyle(tab.driving == nil ? Color.inkMuted : .sageText).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, Spacing.x3)
        .padding(.horizontal, Spacing.x4)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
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
