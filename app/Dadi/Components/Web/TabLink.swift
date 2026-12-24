import MarkdownView
import SwiftUI

/// A link to a tab of any kind (web, file, terminal, session), as messages carry them: `tab://` and the tab's id, the same as thaali writes and reads.
struct TabLink: Hashable {
    static let scheme = "tab://"

    let id: String

    /// Reads a link target as an agent writes it; nil for anything that is not `tab://` and an id.
    init?(href: String) {
        guard href.hasPrefix(Self.scheme), let id = String(href.dropFirst(Self.scheme.count)).removingPercentEncoding,
              !id.isEmpty, !id.contains(where: { $0 == "/" || $0 == "?" || $0 == "#" || $0.isWhitespace }) else { return nil }
        self.id = id
    }

    /// The area whose popover holds the tab, or nil when the tree has no such browser tab. Nil is a verdict only once the tree is read.
    static func area(of id: String, in tree: WebTree) -> WebArea? {
        guard let tab = tree.tabs.first(where: { $0.id == id && $0.isWeb && $0.place == .box }) else { return nil }
        return tree.workspaces.first { $0.id == tab.workspaceId }?.isAgent == true ? .agents : .workspace(tab.workspaceId)
    }

    /// What the tree says of the tab `id` names, once the tree is read.
    enum Standing: Equatable {
        /// A browser tab, shown in its area's popover.
        case browser
        /// A file, terminal or session tab, which only the desktop shows; `kind` is Nas's, and `title` is the tab's.
        case desktop(kind: String, title: String)
        /// No such tab, or a terminal or session that has ended.
        case closed
    }

    /// What the tree says the tab `id` names; `.closed` is a verdict only once the tree is read.
    static func standing(of id: String, in tree: WebTree) -> Standing {
        guard let tab = tree.tabs.first(where: { $0.id == id }) else { return .closed }
        if tab.isWeb { return area(of: id, in: tree) == nil ? .closed : .browser }
        return tab.state == "gone" ? .closed : .desktop(kind: tab.kind, title: tab.title ?? "")
    }
}

/// Where a tapped tab link opens: the popover of the tab's area, at that tab.
struct TabTarget: Identifiable {
    let id: String
    let area: WebArea
}

/// Draws a Markdown link to a tab: a globe before its title in the link's ink; once the tree is read and no longer holds the
/// tab, the title is struck through and followed by "Tab closed". A press opens a browser tab in the browser's popover. A
/// file, terminal or session tab shows its own icon and title and "Open on desktop", and does nothing.
struct TabLinkRenderer: MarkdownLinkRenderer {
    func makeBody(configuration: MarkdownLinkRendererConfiguration) -> some View {
        TabLinkView(configuration: configuration)
    }
}

private struct TabLinkView: View {
    let configuration: MarkdownLinkRendererConfiguration

    @Environment(\.openURL) private var openURL
    @Environment(WebStore.self) private var web: WebStore?

    private static func symbol(of kind: String) -> String {
        switch kind {
        case "file": "doc.text"
        case "terminal": "terminal"
        case "session": "text.bubble"
        default: "macwindow"
        }
    }

    var body: some View {
        if let link = TabLink(href: configuration.url.absoluteString) {
            let standing = web?.tree.map { TabLink.standing(of: link.id, in: $0) }
            let gone = standing == .closed
            if case .desktop(let kind, let title) = standing {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.x1) {
                    Image(systemName: Self.symbol(of: kind)).font(.footnote).imageScale(.medium)
                    if title.isEmpty { configuration.label.lineLimit(2) } else { Text(title).lineLimit(2) }
                    Text("Open on desktop").font(.caption).foregroundStyle(.inkMuted)
                }
                .foregroundStyle(Color.linkInk)
                .accessibilityElement(children: .combine)
                .accessibilityHint("Opens on the desktop only")
            } else {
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
            }
        } else {
            configuration.label
        }
    }
}
