import SwiftUI
import UIKit

/// The hold menus of the workspace list. They hold what a gesture on the phone cannot do yet: pinning, moving between
/// folders and workspaces, returning to a pin, and ending a tab.
extension WebTabList {
    /// The hold menu of a tab. One of the owner's own offers, in order: Pin or Unpin (a tab in a folder is always pinned,
    /// so it is moved out instead) and, for a pinned tab that has left its pin, the return and the update; Move to folder
    /// and, for a page, Move to workspace; its address or path; then Unload (a loaded page, on this phone only; a
    /// terminal whose shell runs) or Delete. Unloading or deleting a running terminal ends its shell, so each sits one
    /// press further in. An agent's tab offers only its address.
    func menu(for tab: WebTab, in tree: WebTree) -> [[HoldItem]] {
        let own = workspace != nil && (tab.place == .local || !tab.isWeb)
        var sections: [[HoldItem]] = []
        if own, !tab.isNew {
            var pin: [HoldItem] = []
            if tab.folderId == nil {
                pin.append(HoldItem(title: tab.pinned ? "Unpin" : "Pin", symbol: tab.pinned ? "pin.slash" : "pin") { store.setPinned(tab, !tab.pinned) })
            }
            if tab.isWeb, tab.pinned, store.isAway(tab) {
                pin.append(HoldItem(title: "Return to pin", symbol: "arrow.uturn.backward") { store.returnToPin(tab) })
                pin.append(HoldItem(title: "Update pinned tab", symbol: "pin.circle") { store.updatePin(tab) })
            }
            if tab.hasLeftPin {
                pin.append(HoldItem(title: tab.isFile ? "Back to pinned place" : "Back to pinned folder", symbol: "arrow.uturn.backward") { Task { await store.returnHome(tab) } })
                pin.append(HoldItem(title: "Pin here", symbol: "pin.circle") { Task { await store.pinHere(tab) } })
            }
            sections.append(pin)
            sections.append(moves(tab, in: tree))
        }
        if tab.isWeb, let address = tab.url {
            sections.append([HoldItem(title: "Copy address", symbol: "link") { copy(address) }])
        } else if let path = WebTab.plainPath(tab.path) {
            sections.append([HoldItem(title: "Copy path", symbol: "doc.on.doc") { copy(path) }])
        }
        guard own else { return sections }
        if tab.isTerminal {
            var ends: [HoldItem] = []
            if !tab.isGone {
                ends.append(HoldItem(title: WebTabEnd.unload.title, symbol: WebTabEnd.unload.symbol, children: [
                    HoldItem(title: "End shell and unload", symbol: WebTabEnd.unload.symbol, destructive: true) { store.unload(tab) },
                ]))
            }
            ends.append(HoldItem(title: WebTabEnd.delete.title, symbol: WebTabEnd.delete.symbol, children: [
                HoldItem(title: tab.isGone ? "Delete terminal" : "End shell and delete", symbol: "trash", destructive: true) { store.delete(tab) },
            ]))
            sections.append(ends)
        } else {
            let end = WebTabEnd(loaded: store.isLoaded(tab))
            sections.append([HoldItem(title: end.title, symbol: end.symbol, destructive: end == .delete) {
                if end == .unload { store.unload(tab) } else { store.delete(tab) }
            }])
        }
        return sections
    }

    /// Where `tab` can go: out of its folder, into another, into a new one, and, for a page, to another workspace.
    private func moves(_ tab: WebTab, in tree: WebTree) -> [HoldItem] {
        var folders: [HoldItem] = []
        if tab.folderId != nil {
            folders.append(HoldItem(title: "Out of folder", symbol: "arrow.up.left") { Task { await store.move(tab, into: nil) } })
        }
        for folder in tree.folders where folder.workspaceId == tab.workspaceId && folder.id != tab.folderId {
            folders.append(HoldItem(title: folder.name, symbol: "folder") { Task { await store.move(tab, into: folder) } })
        }
        folders.append(HoldItem(title: "New folder", symbol: "folder.badge.plus") { begin(.folder(holding: tab), with: "") })
        var items = [HoldItem(title: "Move to folder", symbol: "folder", children: folders)]
        let others = tree.spaces.filter { $0.id != tab.workspaceId && !$0.isPending }
        if tab.isWeb, !others.isEmpty {
            items.append(HoldItem(title: "Move to workspace", symbol: "rectangle.stack", children: others.map { space in
                HoldItem(title: space.name) { Task { await store.move(tab, to: space) } }
            }))
        }
        return items
    }

    /// The hold menu of a folder: Rename and, once it holds nothing, Delete.
    func menu(for folder: WebFolder, empty: Bool) -> [[HoldItem]] {
        var sections = [[HoldItem(title: "Rename", symbol: "pencil") { begin(.rename(folder), with: folder.name) }]]
        if empty { sections.append([HoldItem(title: "Delete", symbol: "trash", destructive: true) { Task { await store.delete(folder) } }]) }
        return sections
    }

    /// Copies `text`, with the haptic and the word that says so.
    func copy(_ text: String) {
        UIPasteboard.general.string = text
        copies += 1
        Health.shared.say("Copied")
    }
}
