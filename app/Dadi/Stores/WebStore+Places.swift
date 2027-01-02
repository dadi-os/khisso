import Foundation

/// The writes that wait for the box: moving a tab, folders, a file tab's place and pin, and the tabs the box owns. Nothing
/// is shown before the box has answered, so a refusal or a box out of reach leaves the list as the box has it, and
/// `writeProblem` says why where the list is.
@MainActor
extension WebStore {
    /// The name this phone signs a file tab's place with.
    static let device = "khisso"

    /// Runs `write`, then reads the tree again. False, with `writeProblem`, when the box refused or did not answer.
    @discardableResult
    func settle(_ label: String, _ write: () async throws -> Void) async -> Bool {
        do {
            try await write()
            writeProblem = nil
            await load()
            return true
        } catch {
            writeProblem = "Couldn’t \(label): \(Self.why(error))"
            await load()
            return false
        }
    }

    /// Why a write failed, in the list's words.
    nonisolated static func why(_ error: Error) -> String {
        if error is URLError { return "the box is out of reach." }
        switch (error as? ServiceError)?.type {
        case "terminal_busy": return "a command is running in it."
        case "terminal_gone": return "its shell has ended."
        case "folder_not_empty": return "it still holds tabs."
        case "tab_in_folder": return "a tab in a folder stays pinned."
        default: return error.localizedDescription
        }
    }

    // MARK: Moving

    /// Moves `tab` into `folder` of its workspace (where the box pins it), or to the top of the workspace for nil. A shake
    /// takes it back.
    func move(_ tab: WebTab, into folder: WebFolder?) async {
        let before = current(tab)
        let there = WebTabPatch(folderId: folder?.id ?? "")
        let back = WebTabPatch(pinned: before.pinned ? nil : false, folderId: before.folderId ?? "")
        guard await settle("move the tab", { try await nas.setTab(tab.id, there) }) else { return }
        undo?.record(key: "web-move-\(tab.id)", name: "Move Tab") { [weak self] in
            Task { await self?.settle("move the tab back") { try await self?.nas.setTab(tab.id, back) } }
        } redo: { [weak self] in
            Task { await self?.settle("move the tab") { try await self?.nas.setTab(tab.id, there) } }
        }
    }

    /// Moves a page to another workspace, keeping its pin. Its page here is unloaded, since each workspace keeps its own
    /// sign-ins. A file or terminal tab stays in its workspace: the box refuses the move.
    func move(_ tab: WebTab, to workspace: WebWorkspace) async {
        await settle("move the tab") {
            try await nas.setTab(tab.id, WebTabPatch(workspaceId: workspace.id))
            drop(tab.id)
        }
    }

    /// Carries out a drop's plan: the tab or folder takes its place once the box has answered. A shake puts a tab back
    /// where it was.
    func carry(_ plan: WebDropPlan) async {
        guard let tree else { return }
        switch plan {
        case .blocked:
            return
        case .placeFolder(let id, let index):
            guard let folder = tree.folders.first(where: { $0.id == id }) else { return }
            let was = tree.section(of: folder.workspaceId, folder: nil, pinned: true).firstIndex(of: id) ?? 0
            guard await placeFolder(id, at: index) else { return }
            undo?.record(key: "web-place-\(id)", name: "Move Folder") { [weak self] in
                Task { await self?.placeFolder(id, at: was) }
            } redo: { [weak self] in
                Task { await self?.placeFolder(id, at: index) }
            }
        case .place(let id, let pinned, let folder, let index):
            guard let tab = tree.tabs.first(where: { $0.id == id }) else { return }
            let was = tree.section(of: tab.workspaceId, folder: tab.folderId, pinned: tab.pinned)
            let before = WebDropPlan.place(tab: id, pinned: tab.pinned, folder: tab.folderId, index: was.firstIndex(of: id) ?? was.count)
            guard await settle("move the tab", { try await nas.setTab(id, Self.patch(placing: tab, plan, in: tree)) }) else { return }
            undo?.record(key: "web-place-\(id)", name: "Move Tab") { [weak self] in
                Task { await self?.replace(id, before) }
            } redo: { [weak self] in
                Task { await self?.replace(id, .place(tab: id, pinned: pinned, folder: folder, index: index)) }
            }
        }
    }

    /// Places folder `id` at `index` among the pinned rows of its workspace as they are now.
    @discardableResult
    private func placeFolder(_ id: String, at index: Int) async -> Bool {
        guard let tree, let folder = tree.folders.first(where: { $0.id == id }) else { return false }
        let rest = tree.section(of: folder.workspaceId, folder: nil, pinned: true).filter { $0 != id }
        return await settle("move the folder") { try await nas.placeFolder(id, after: index > 0 && !rest.isEmpty ? rest[min(index, rest.count) - 1] : "") }
    }

    /// Places tab `id` as `plan` says against the tree as it is now, for an undo or a redo.
    private func replace(_ id: String, _ plan: WebDropPlan) async {
        guard let tree, let tab = tree.tabs.first(where: { $0.id == id }) else { return }
        await settle("move the tab") { try await nas.setTab(id, Self.patch(placing: tab, plan, in: tree)) }
    }

    /// The one write that places `tab` as `plan` says: the sibling it lands after, with its folder when that changes, and
    /// its pin when it crosses between the tiers of the root. A tab leaving a folder for the temporary tier is unpinned
    /// in the same write only by an undo, since a drop never asks for it.
    nonisolated static func patch(placing tab: WebTab, _ plan: WebDropPlan, in tree: WebTree) -> WebTabPatch {
        guard case .place(_, let pinned, let folder, let index) = plan else { return WebTabPatch() }
        let rest = tree.section(of: tab.workspaceId, folder: folder, pinned: pinned).filter { $0 != tab.id }
        var patch = WebTabPatch(after: index > 0 && !rest.isEmpty ? rest[min(index, rest.count) - 1] : "")
        if folder != tab.folderId { patch.folderId = folder ?? "" }
        if folder == nil && pinned != tab.pinned { patch.pinned = pinned }
        return patch
    }

    // MARK: Terminals

    /// A session on terminal tab `tab`'s shell, not yet attached; whoever shows the shell starts and stops it.
    func terminal(_ tab: WebTab) -> TerminalSession {
        TerminalSession(tab: tab.id, gone: tab.isGone) { [nas] id, cols, rows in try await nas.pty(tab: id, cols: cols, rows: rows) }
    }

    /// Unloads a terminal tab: its shell ends with everything running in it, and the tab stays on every device at the
    /// folder it was in. The box answers first; nothing brings what was running back.
    func unloadTerminal(_ tab: WebTab) async {
        await settle("unload the terminal") { try await nas.unloadTerminal(tab.id) }
    }

    /// Loads an unloaded terminal tab: the box starts a shell in the folder the tab was left in, with its history. The
    /// box leaves a terminal whose shell runs as it is.
    func loadTerminal(_ tab: WebTab) async {
        await settle("start the shell") { _ = try await nas.opened(tab.id) }
    }

    // MARK: Folders

    /// Makes a folder named `name` in `workspace` and, when `tab` is given, moves that tab into it.
    func createFolder(named name: String, in workspace: String, holding tab: WebTab? = nil) async {
        let named = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !named.isEmpty else { return }
        await settle("make the folder") {
            let made = try await nas.createFolder(in: workspace, name: named)
            if let tab { try await nas.setTab(tab.id, WebTabPatch(folderId: made.id)) }
        }
    }

    /// Renames a folder. A shake takes it back.
    func rename(_ folder: WebFolder, to name: String) async {
        let named = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !named.isEmpty, named != folder.name else { return }
        guard await settle("rename the folder", { try await nas.renameFolder(folder.id, to: named) }) else { return }
        undo?.record(key: "web-folder-\(folder.id)", name: "Rename Folder") { [weak self] in
            Task { await self?.settle("rename the folder") { try await self?.nas.renameFolder(folder.id, to: folder.name) } }
        } redo: { [weak self] in
            Task { await self?.settle("rename the folder") { try await self?.nas.renameFolder(folder.id, to: named) } }
        }
    }

    /// Deletes an empty folder; the box refuses one that holds tabs.
    func delete(_ folder: WebFolder) async {
        await settle("delete the folder") { try await nas.removeFolder(folder.id) }
    }

    // MARK: A file tab's place, and pins the box keeps

    /// Moves a file tab to `path`: the one write of where it is. What is being looked at never calls this.
    func setPlace(of tab: WebTab, to path: String) async {
        await settle("move the tab here") { try await nas.setTab(tab.id, WebTabPatch(path: path, device: Self.device)) }
    }

    /// Pins a file or terminal tab where it is now: an unpinned tab is pinned, a pinned one has its pin moved.
    func pinHere(_ tab: WebTab) async {
        let now = current(tab)
        guard now.pinned else { return setPinned(now, true) }
        await settle("update the pin") {
            try await nas.setTab(tab.id, now.isFile ? WebTabPatch(pinnedPath: now.path) : WebTabPatch(pinnedCwd: now.terminal?.cwd))
        }
    }

    /// Returns a pinned file or terminal tab to its pin. The box refuses a terminal with a command running.
    func returnHome(_ tab: WebTab) async {
        await settle("return to the pin") { try await nas.setTab(tab.id, WebTabPatch(home: true)) }
    }

    // MARK: Tabs the box owns

    /// Keeps the file or folder at `path` as a pinned file tab of `workspace`. It is asked from a link in a message, away
    /// from the list, so a failure is a notice. False when the box did not make the tab.
    @discardableResult
    func keep(_ path: String, named name: String, in workspace: WebWorkspace) async -> Bool {
        do {
            _ = try await LocalNotice.watching("web.keep", "Couldn’t keep \(name) in \(workspace.name)") {
                try await nas.createBoxTab(in: workspace.id, WebBoxTabCreate(kind: "file", path: path, pinned: true))
            }
            await load()
            return true
        } catch {
            return false
        }
    }

    /// Turns a tab that shows nothing (a new tab, or a blank page of this phone) into a file tab at `path`, or into a
    /// terminal for nil; the tab that comes of it, nil when the box did not make it. A new tab becomes the other kind
    /// in place. A blank page is a pointer of this phone's, so the box's tab is made after it and the blank page deleted.
    func turn(_ tab: WebTab, intoFileAt path: String?) async -> WebTab? {
        let now = current(tab)
        var made: WebTab?
        await settle(path == nil ? "open a terminal" : "open the files") {
            if now.isNew {
                made = try await nas.become(tab.id, WebBecome(kind: path == nil ? "terminal" : "file", path: path))
            } else {
                // A blank page the box has is deleted with the same answer awaited; one still on its way is taken back.
                let held = servedTree?.tabs.contains { $0.id == tab.id } == true
                made = try await nas.createBoxTab(in: now.workspaceId, WebBoxTabCreate(kind: path == nil ? "terminal" : "file", path: path, after: held ? tab.id : nil))
                if held {
                    drop(tab.id)
                    try await nas.removeTab(tab.id)
                } else {
                    discard(now)
                }
            }
        }
        return made
    }

    /// Makes a new tab a page of this phone at `url`, which the caller then lights.
    func turn(_ tab: WebTab, intoPageAt url: URL) async -> WebTab? {
        var made: WebTab?
        await settle("open the page") {
            made = try await nas.become(tab.id, WebBecome(kind: "web", url: url.absoluteString, where_: "local"))
        }
        return made
    }

    /// Pins or unpins a file or terminal tab. The box answers first, since the tab is the box's. A shake takes it back.
    func pin(_ tab: WebTab, _ pinned: Bool) async {
        guard await settle(pinned ? "pin the tab" : "unpin the tab", { try await nas.setTab(tab.id, WebTabPatch(pinned: pinned)) }) else { return }
        undo?.record(key: "web-pin-\(tab.id)", name: pinned ? "Pin Tab" : "Unpin Tab") { [weak self] in
            Task { await self?.settle(pinned ? "unpin the tab" : "pin the tab") { try await self?.nas.setTab(tab.id, WebTabPatch(pinned: !pinned)) } }
        } redo: { [weak self] in
            Task { await self?.settle(pinned ? "pin the tab" : "unpin the tab") { try await self?.nas.setTab(tab.id, WebTabPatch(pinned: pinned)) } }
        }
    }

    /// Deletes a tab the box owns; the box answers first. Deleting a terminal ends its shell and everything running in
    /// it, and nothing brings it back. A shake makes a file tab again where it was.
    func deleteBoxTab(_ tab: WebTab) async {
        let gone = current(tab)
        guard await settle(gone.isTerminal ? "delete the terminal" : "delete the tab", { try await nas.removeTab(tab.id) }) else { return }
        guard gone.isFile, let path = gone.path else { return }
        /// The id the tab has now, which changes when an undo makes it again.
        var held = gone.id
        undo?.record(key: "web-delete-\(tab.id)", name: "Delete Tab") { [weak self] in
            Task {
                await self?.settle("bring the tab back") {
                    let body = WebBoxTabCreate(kind: "file", path: path, pinned: gone.pinned ? true : nil, folderId: gone.folderId)
                    if let made = try await self?.nas.createBoxTab(in: gone.workspaceId, body) { held = made.id }
                }
            }
        } redo: { [weak self] in
            Task { await self?.settle("delete the tab") { try await self?.nas.removeTab(held) } }
        }
    }
}
