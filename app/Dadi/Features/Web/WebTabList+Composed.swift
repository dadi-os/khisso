import SwiftUI
import UIKit

/// A composed tab in the workspace's list. It is one row, in the seat its tabs share, that opens in place onto its
/// panes, as a folder opens onto its tabs; a pane then opens as the tab it is, one at a time. The hold menu acts on
/// the whole: Rename, Return to pins for a pinned one that has left them, Unload and Delete. A pane has no Unload,
/// Delete, pin or move of its own, and no row is moved into or out of a composed tab here: arranging is the desk's.
extension WebTabList {
    /// The composed tab's row and, while it is open, its panes under it, inset.
    @ViewBuilder
    func group(_ composed: WebComposed, in tree: WebTree, last: Bool, inset: CGFloat = 0) -> some View {
        let unfolded = composed.isReadable && opened.contains(composed.id)
        if naming == .composed(composed.tab) {
            WebNameRow(text: $name, prompt: "Name", symbol: TabLink.symbol(of: "composed"), submit: finishNaming, cancel: stopNaming).id(Self.namingRow)
        } else {
            HoldCell(action: { if composed.isReadable { opened.formSymmetricDifference([composed.id]) } }, corner: Radius.control, menu: menu(for: composed)) {
                WebComposedRow(composed: composed, lit: store.isLoaded(composed), open: unfolded).padding(.leading, inset)
            }
            .modifier(dropMark(.tab(composed.id)))
            .accessibilityIdentifier("web-composed-\(composed.id)")
        }
        if !last || unfolded { Hairline().padding(.leading, Spacing.x4 + inset).padding(.trailing, Spacing.x4) }
        if unfolded {
            ForEach(composed.panes) { pane in
                let end = last && pane.id == composed.panes.last?.id
                VStack(spacing: 0) {
                    HoldCell(action: { open(pane) }, corner: Radius.control, menu: menu(forPane: pane)) {
                        WebTabRow(tab: pane, lit: store.isLoaded(pane), active: pane.id == active) { await store.icon(of: pane) }.equatable()
                            .padding(.leading, inset + Spacing.x5)
                    }
                    .accessibilityIdentifier("web-pane-\(pane.id)")
                    if !end { Hairline().padding(.leading, Spacing.x4 + inset + Spacing.x5).padding(.trailing, Spacing.x4) }
                }
                .transition(.opacity)
            }
        }
    }

    /// Opens the composed tab that holds the tab last viewed, or that a link named, so the list shows where it was.
    func reveal() {
        guard let active, let tab = store.tree?.tabs.first(where: { $0.id == active }) else { return }
        if let holder = tab.composedIn ?? (tab.isComposed ? tab.id : nil) { opened.insert(holder) }
    }

    /// The hold menu of a composed tab. Rename; for a pinned one that has left its pins, the return; then Unload while
    /// anything of it is loaded, and Delete. Delete takes every pane with it and Unload ends a running shell, so each
    /// of those sits one press further in. One that cannot be read can still be renamed and deleted.
    func menu(for composed: WebComposed) -> [[HoldItem]] {
        var sections = [[HoldItem(title: "Rename", symbol: "pencil") { begin(.composed(composed.tab), with: composed.tab.name) }]]
        if store.isAway(composed) {
            sections.append([HoldItem(title: "Return to pins", symbol: "arrow.uturn.backward") { Task { await store.returnHome(composed) } }])
        }
        var ends: [HoldItem] = []
        if store.isLoaded(composed) {
            let unload: () -> Void = { Task { await store.unload(composed) } }
            if store.runsShell(composed) {
                ends.append(HoldItem(title: WebTabEnd.unload.title, symbol: WebTabEnd.unload.symbol, children: [
                    HoldItem(title: "End shell and unload", symbol: WebTabEnd.unload.symbol, destructive: true, perform: unload),
                ]))
            } else {
                ends.append(HoldItem(title: WebTabEnd.unload.title, symbol: WebTabEnd.unload.symbol, perform: unload))
            }
        }
        let count = composed.panes.count
        ends.append(HoldItem(title: WebTabEnd.delete.title, symbol: WebTabEnd.delete.symbol, children: [
            HoldItem(title: count > 0 ? "Delete \(count) tabs" : "Delete", symbol: "trash", destructive: true) { Task { await store.delete(composed) } },
        ]))
        sections.append(ends)
        return sections
    }

    /// The hold menu of a pane: what is the pane's own. For a pinned one that has left its pin, the return and the
    /// update, as any tab; then its address or path.
    func menu(forPane pane: WebTab) -> [[HoldItem]] {
        var sections: [[HoldItem]] = []
        if pane.isWeb, pane.pinned, store.isAway(pane) {
            sections.append([
                HoldItem(title: "Return to pin", symbol: "arrow.uturn.backward") { store.returnToPin(pane) },
                HoldItem(title: "Update pinned tab", symbol: "pin.circle") { store.updatePin(pane) },
            ])
        }
        if pane.hasLeftPin {
            sections.append([
                HoldItem(title: pane.isFile ? "Back to pinned place" : "Back to pinned folder", symbol: "arrow.uturn.backward") { Task { await store.returnHome(pane) } },
                HoldItem(title: "Pin here", symbol: "pin.circle") { Task { await store.pinHere(pane) } },
            ])
        }
        if pane.isWeb, let address = pane.url {
            sections.append([HoldItem(title: "Copy address", symbol: "link") { copy(address) }])
        } else if let path = WebTab.plainPath(pane.path) {
            sections.append([HoldItem(title: "Copy path", symbol: "doc.on.doc") { copy(path) }])
        }
        return sections
    }
}
