import SwiftUI

/// The tabs of the workspace as a short row of icons above the viewer's bar, around the tab on show: a loaded page in full
/// colour, an unloaded pointer only its letter tile, the open tab ringed in sage. A tap shows that tab (an unloaded one
/// shows its Load page button, it does not load). Hidden while the workspace has only one tab.
struct WebTabStrip: View {
    let store: WebStore
    let area: WebArea
    /// The id of the tab on show.
    let current: String
    /// Shows a tab without loading it.
    let show: (WebTab) -> Void

    /// The most icons the row draws.
    static let limit = 7

    /// The ids of `ids` that fit in `limit`, as a window that keeps `current` inside it and as central as the ends allow.
    static func visible(_ ids: [String], around current: String, limit: Int = limit) -> [String] {
        guard ids.count > limit, let at = ids.firstIndex(of: current) else { return ids }
        let start = min(max(at - limit / 2, 0), ids.count - limit)
        return Array(ids[start..<start + limit])
    }

    var body: some View {
        let tabs = store.tabs(in: area)
        let shown = Self.visible(tabs.map(\.id), around: current)
        if tabs.count > 1 {
            HStack(spacing: Spacing.x2) {
                ForEach(tabs.filter { shown.contains($0.id) }) { tab in
                    Button { show(tab) } label: {
                        WebFavicon(name: tab.heading, size: 28, loaded: store.isLoaded(tab) || tab.place == .box, key: tab.faviconUrl) { await store.icon(of: tab) }
                            .overlay { if tab.id == current { RoundedRectangle(cornerRadius: 28 * 0.3, style: .continuous).strokeBorder(Color.sageDeep, lineWidth: 2) } }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(tab.heading)
                    .accessibilityValue(tab.id == current ? "Open" : store.isLoaded(tab) ? "" : "Not loaded")
                }
            }
            .dadiAnimation(Motion.settle, value: current)
            .frame(maxWidth: .infinity)
            .transition(.opacity.combined(with: .move(edge: .bottom)))
        }
    }
}
