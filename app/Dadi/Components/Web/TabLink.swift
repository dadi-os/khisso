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

    /// The area whose popover holds the tab, of whatever kind; nil when the list has no such tab, which a list just read
    /// means is closed.
    static func area(of id: String, in tree: WebTree) -> WebArea? {
        guard let tab = tree.tabs.first(where: { $0.id == id && $0.isShown }) else { return nil }
        return tree.workspaces.first { $0.id == tab.workspaceId }?.isAgent == true ? .agents : .workspace(tab.workspaceId)
    }

    /// The glyph of `tab` as its row shows it: a file tab by what it is at, a folder when its place has no extension.
    static func symbol(of tab: WebTab) -> String {
        guard tab.isFile, let path = WebTab.plainPath(tab.path) else { return symbol(of: tab.kind) }
        return FileSymbol.of(path: path, folder: (path as NSString).pathExtension.isEmpty)
    }

    /// The glyph of a tab of Nas's `kind`, as a link to it and its row show.
    static func symbol(of kind: String) -> String {
        switch kind {
        case "web": "globe"
        case "file": "doc.text"
        case "terminal": "terminal"
        case "new": "plus.square.dashed"
        case "composed": "rectangle.split.2x1"
        default: "macwindow"
        }
    }
}

extension WebTab {
    /// The file or folder a file tab is at; nil for another kind.
    var file: FileLink? {
        guard isFile, let path, !path.isEmpty else { return nil }
        return FileLink(href: path) ?? FileLink(path: path, folder: (path as NSString).pathExtension.isEmpty)
    }
}

/// Where a tapped tab link opens: the popover of the tab's area, at that tab.
struct TabTarget: Identifiable {
    let id: String
    let area: WebArea
}
