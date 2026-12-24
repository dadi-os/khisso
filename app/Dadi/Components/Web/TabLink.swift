import MarkdownView
import SwiftUI

/// A link to an agent's browser tab, as messages carry them: `tab://` and the tab's id, the same as thaali writes and reads.
struct TabLink: Hashable {
    static let scheme = "tab://"

    let id: String

    /// Reads a link target as an agent writes it; nil for anything that is not `tab://` and an id.
    init?(href: String) {
        guard href.hasPrefix(Self.scheme), let id = String(href.dropFirst(Self.scheme.count)).removingPercentEncoding,
              !id.isEmpty, !id.contains(where: { $0 == "/" || $0 == "?" || $0 == "#" || $0.isWhitespace }) else { return nil }
        self.id = id
    }

    /// The area whose popover holds the tab, or nil when the tree has no such agent tab. Nil is a verdict only once the tree is read.
    static func area(of id: String, in tree: WebTree) -> WebArea? {
        guard let tab = tree.tabs.first(where: { $0.id == id && $0.place == .box }) else { return nil }
        return tree.workspaces.first { $0.id == tab.workspaceId }?.isAgent == true ? .agents : .workspace(tab.workspaceId)
    }
}

/// Where a tapped tab link opens: the popover of the tab's area, at that tab.
struct TabTarget: Identifiable {
    let id: String
    let area: WebArea
}

/// Draws a Markdown link to a tab: a globe before its title in the link's ink; once the tree is read and no longer holds the
/// tab, the title is struck through and followed by "Tab closed". A press opens the tab in the browser's popover.
struct TabLinkRenderer: MarkdownLinkRenderer {
    func makeBody(configuration: MarkdownLinkRendererConfiguration) -> some View {
        TabLinkView(configuration: configuration)
    }
}

private struct TabLinkView: View {
    let configuration: MarkdownLinkRendererConfiguration

    @Environment(\.openURL) private var openURL
    @Environment(WebStore.self) private var web: WebStore?

    var body: some View {
        if let link = TabLink(href: configuration.url.absoluteString) {
            let gone = web?.tree.map { TabLink.area(of: link.id, in: $0) == nil } ?? false
            Button { openURL(configuration.url) } label: {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.x1) {
                    Image(systemName: "globe").font(.footnote).imageScale(.medium)
                    configuration.label.strikethrough(gone).opacity(gone ? 0.7 : 1).lineLimit(2)
                    if gone { Text("Tab closed").font(.caption).foregroundStyle(.inkMuted) }
                }
                .foregroundStyle(Color.linkInk)
            }
            .buttonStyle(.plain)
            .disabled(gone)
            .accessibilityHint("Opens the tab in the browser")
            .accessibilityAddTraits(.isLink)
        } else {
            configuration.label
        }
    }
}
