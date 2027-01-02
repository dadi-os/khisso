import Foundation

/// What the phone does to a composed tab, always to the whole of it: rename, unload, delete and the return to its pins.
/// Each waits for the box, which applies it to the tab and its panes in one step. The phone never arranges: it sends no
/// layout, and it never pins, moves or deletes a pane on its own.
@MainActor
extension WebStore {
    /// Every tab `area` can put on show: its rows, with a composed tab's panes in its place.
    func opens(in area: WebArea) -> [WebTab] { tree?.opens(in: area) ?? [] }

    /// The composed tab that holds `tab` as a pane, as the tree reads it now; nil for a tab with a row of its own.
    func composed(holding tab: WebTab) -> WebComposed? { tree?.composed(holding: tab.id) }

    /// Whether anything of `composed` is loaded: a pane's page on this phone, or a pane's shell on the box.
    func isLoaded(_ composed: WebComposed) -> Bool {
        composed.panes.contains { $0.isTerminal ? !$0.isGone : isLoaded($0) }
    }

    /// Whether a shell of `composed` runs, which unloading or deleting it ends.
    func runsShell(_ composed: WebComposed) -> Bool { composed.panes.contains { $0.isTerminal && !$0.isGone } }

    /// Whether a pinned composed tab has left its pins: its arrangement differs from the pinned one, or a pane is
    /// somewhere other than its own pin.
    func isAway(_ composed: WebComposed) -> Bool {
        guard composed.tab.pinned else { return false }
        if let pinned = composed.tab.pinnedLayout, let layout = composed.layout, !layout.matches(pinned) { return true }
        return composed.panes.contains { $0.isWeb ? isAway($0) : $0.hasLeftPin }
    }

    /// Renames a composed tab. A blank name changes nothing. A shake takes it back.
    func rename(_ tab: WebTab, to name: String) async {
        let named = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let before = current(tab).name
        guard !named.isEmpty, named != before else { return }
        guard await settle("rename the tab", { try await nas.setTab(tab.id, WebTabPatch(name: named)) }) else { return }
        undo?.record(key: "web-composed-name-\(tab.id)", name: "Rename Tab") { [weak self] in
            Task { await self?.settle("rename the tab") { try await self?.nas.setTab(tab.id, WebTabPatch(name: before)) } }
        } redo: { [weak self] in
            Task { await self?.settle("rename the tab") { try await self?.nas.setTab(tab.id, WebTabPatch(name: named)) } }
        }
    }

    /// Unloads a composed tab: every pane as its kind does. The pages this phone holds are let go here, and the box ends
    /// the shells. The arrangement, every address and every pin stay, so it opens again where it was left.
    func unload(_ composed: WebComposed) async {
        for pane in composed.panes where pane.isWeb { drop(pane.id) }
        await settle("unload the tab") { try await nas.unloadComposed(composed.id) }
    }

    /// Deletes a composed tab with its panes; the box answers first, and ends any shell among them.
    func delete(_ composed: WebComposed) async {
        guard await settle("delete the tab", { try await nas.removeTab(composed.id) }) else { return }
        for pane in composed.panes {
            reporting[pane.id]?.cancel()
            reporting[pane.id] = nil
            drop(pane.id)
        }
    }

    /// Returns a pinned composed tab to its pins: the box sets the arrangement back, then each pane that has left its
    /// own pin goes home the way a tab does. A terminal with a command running stays, and the list says so.
    func returnHome(_ composed: WebComposed) async {
        guard composed.tab.pinned else { return }
        let away = composed.panes.filter { !$0.isWeb && $0.hasLeftPin }
        await settle("return to the pins") {
            try await nas.setTab(composed.id, WebTabPatch(home: true))
            for pane in away { try await nas.setTab(pane.id, WebTabPatch(home: true)) }
        }
        for pane in composed.panes where pane.isWeb { returnToPin(pane) }
    }
}
