import Foundation

/// A change to the owner's browser that is already on screen and has still to reach Nas, as the outbox keeps it (on disk, in order).
/// Every kind is safe to send twice: a create names its tab, and deleting what is gone counts as done.
enum WebChange: Codable, Sendable, Equatable {
    /// Makes a tab under the id the phone minted; `after` places it in its partition (`""` is first, nil last).
    case create(id: String, workspace: String, url: String, title: String?, after: String?, pinned: Bool, folder: String? = nil)
    case delete(id: String)
    /// Pins or unpins a tab, or changes a pinned tab's bookmark.
    case patch(id: String, WebTabPatch)
    /// What the page on this phone shows.
    case local(id: String, WebLocalReport)
    /// The phone lit the pointer.
    case opened(id: String)
    /// Makes a workspace shown under a temporary id; the box mints the real one.
    case newWorkspace(id: String, name: String)

    /// The tab the change is about; nil for a workspace.
    var tab: String? {
        switch self {
        case .create(let id, _, _, _, _, _, _), .delete(let id), .patch(let id, _), .local(let id, _), .opened(let id): id
        case .newWorkspace: nil
        }
    }

    /// What a failure to send it is called: "Couldn't <label>".
    var label: String {
        switch self {
        case .create: "open the tab"
        case .delete: "delete the tab"
        case .patch(_, let patch): patch.pinnedUrl != nil ? "update the pinned tab" : "pin the tab"
        case .local, .opened: "record the page"
        case .newWorkspace: "make the workspace"
        }
    }
}

extension WebTree {
    /// The tree as the screen shows it: what the box last said with `changes` laid on top, so a tab opened, deleted, pinned or
    /// navigated here, and a workspace just named, show at once and stay shown through a read of the box that has not seen them.
    func applying(_ changes: [WebChange]) -> WebTree {
        var workspaces = self.workspaces
        var tabs = self.tabs
        for change in changes {
            switch change {
            case .create(let id, let workspace, let url, let title, let after, let pinned, let folder):
                guard !tabs.contains(where: { $0.id == id }) else { continue }
                // A folder's tabs are one list whatever their pin; at the top a tab stands among those pinned as it is.
                func isSibling(_ tab: WebTab) -> Bool { !tab.isPane && tab.workspaceId == workspace && tab.folderId == folder && (folder != nil || tab.pinned == pinned) }
                let siblings = tabs.filter(isSibling).sorted { $0.order < $1.order }
                let index = after == nil ? siblings.count : after == "" ? 0 : min(siblings.count, (siblings.firstIndex { $0.id == after } ?? siblings.count - 1) + 1)
                let order = index < siblings.count ? siblings[index].order : (siblings.last.map { $0.order + 1 } ?? 0)
                for at in tabs.indices where isSibling(tabs[at]) && tabs[at].order >= order { tabs[at].order += 1 }
                tabs.append(WebTab(minted: id, workspace: workspace, folder: folder, order: order, url: url, title: title, pinned: pinned))
            case .delete(let id):
                tabs.removeAll { $0.id == id }
            case .patch(let id, let patch):
                guard let at = tabs.firstIndex(where: { $0.id == id }) else { continue }
                if let pinned = patch.pinned, pinned != tabs[at].pinned {
                    let others = tabs.filter { !$0.isPane && $0.workspaceId == tabs[at].workspaceId && $0.folderId == nil && $0.pinned == pinned }.map(\.order)
                        + (pinned ? folders.filter { $0.workspaceId == tabs[at].workspaceId }.map(\.order) : [])
                    tabs[at].order = pinned ? (others.max() ?? -1) + 1 : (others.min() ?? 1) - 1
                    tabs[at].pinned = pinned
                    tabs[at].pinnedUrl = pinned ? tabs[at].url : nil
                }
                if let pin = patch.pinnedUrl, tabs[at].pinned { tabs[at].pinnedUrl = pin }
            case .local(let id, let report):
                guard let at = tabs.firstIndex(where: { $0.id == id }) else { continue }
                if let url = report.url { tabs[at].url = url; tabs[at].domain = URL(string: url)?.host() }
                if let title = report.title { tabs[at].title = title }
                if let back = report.canBack { tabs[at].canBack = back }
                if let forward = report.canForward { tabs[at].canForward = forward }
            case .opened(let id):
                if let at = tabs.firstIndex(where: { $0.id == id }) { tabs[at].lastOpenedAt = .now }
            case .newWorkspace(let id, let name):
                guard !workspaces.contains(where: { $0.id == id }) else { continue }
                workspaces.append(WebWorkspace(id: id, name: name, order: workspaces.filter { !$0.isAgent }.count, owner: nil, live: nil))
            }
        }
        return WebTree(rev: rev, workspaces: workspaces, folders: folders, tabs: tabs)
    }
}

extension WebTree {
    /// This tree with `tab` in place of the one of its id, or added.
    func with(tab: WebTab) -> WebTree {
        var tabs = self.tabs
        if let at = tabs.firstIndex(where: { $0.id == tab.id }) { tabs[at] = tab } else { tabs.append(tab) }
        return WebTree(rev: rev, workspaces: workspaces, folders: folders, tabs: tabs)
    }

    /// This tree with the workspace the box made, in place of the temporary one `replacing` shows, or added.
    func with(workspace: WebWorkspace, replacing pending: String? = nil) -> WebTree {
        var workspaces = self.workspaces.filter { $0.id != pending }
        if !workspaces.contains(where: { $0.id == workspace.id }) { workspaces.append(workspace) }
        return WebTree(rev: rev, workspaces: workspaces, folders: folders, tabs: tabs)
    }
}
