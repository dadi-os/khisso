import SwiftUI

/// Moving a row of a workspace's list by hand. A hold lifts the row with its menu; a finger that then moves takes the
/// row along, as an icon on the Home Screen. Where the finger is says where the row would go: on the upper or lower half
/// of a tab, before or after it; on a folder, into it; off the rows beside the divider, the end of that tier, which pins
/// or unpins. What letting go would do is Thaali's plan (``WebTree/planDrop(_:on:_:)``), drawn as a line where the row
/// would land or a wash on what would take it, and the box places it (``WebStore/carry(_:)``).
extension WebTabList {
    /// What lets a row be moved.
    func drag(_ item: WebDragged) -> HoldDrag { HoldDrag(key: item.key, field: field) }

    /// Has the list hear its rows move.
    func listen() {
        field.began = { key in dragged = WebDragged(key: key) }
        field.moved = { spot in (over, edge) = target(at: spot) }
        field.ended = { dropped in
            let plan = dropped ? plan : nil
            (dragged, over) = (nil, nil)
            if let plan { Task { await store.carry(plan) } }
        }
    }

    /// What the finger at `spot` is over. Off the rows, it is the end of a tier: of the temporary tabs below the last
    /// pinned row, of the pinned tier above the first temporary one, whichever side of the divider is nearer.
    private func target(at spot: HoldDragSpot) -> (WebDropTarget?, WebDropEdge) {
        func entry(_ key: String?) -> WebDragged? { key.flatMap(WebDragged.init(key:)) }
        func isTemporary(_ key: String?) -> Bool {
            guard case .tab(let id) = entry(key), let tab = store.tree?.tabs.first(where: { $0.id == id }) else { return false }
            return tab.folderId == nil && !tab.pinned
        }
        switch spot {
        case .on(let key, let upper):
            switch entry(key) {
            case .tab(let id): return (.tab(id), upper ? .before : .after)
            case .folder(let id): return (.folder(id), upper ? .before : .after)
            case nil: return (nil, .after)
            }
        case .between(let above, let below, let nearerAbove):
            if above == nil { return (nil, .after) }
            if isTemporary(above) { return (.zone(pinned: false), .after) }
            return (.zone(pinned: below == nil ? false : !isTemporary(below) || nearerAbove), .after)
        }
    }

    /// What letting go where the finger is now would do; nil when nothing would happen there.
    private var plan: WebDropPlan? {
        guard let dragged, let over, let plan = store.tree?.planDrop(dragged, on: over, edge), plan.isDroppable else { return nil }
        return plan
    }

    /// How the row or tier end `target` is marked now, and whether `item` is the row that is moving.
    func dropMark(_ target: WebDropTarget, moving item: WebDragged? = nil) -> WebDropMark {
        var mark = WebDropMark.Kind.none
        if over == target, let plan {
            let lands = switch (plan, target) {
            case (.place, .tab), (.placeFolder, .tab), (.placeFolder, .folder): true
            default: false
            }
            mark = lands ? (edge == .before ? .before : .after) : .takes
        }
        return WebDropMark(mark: mark, moving: item != nil && dragged == item)
    }

    /// One side of the divider: the end of a tier, with room to let go on while that tier is empty.
    func tierEnd(pinned: Bool, empty: Bool) -> some View {
        Color.clear
            .frame(height: empty && dragged != nil ? 44 : Spacing.x2)
            .modifier(dropMark(.zone(pinned: pinned)))
    }
}

/// How a row shows a move in progress: a line on the side the moving row would land, a wash when the row itself would
/// take it, and the moving row's own place dimmed.
struct WebDropMark: ViewModifier {
    /// Where the moving row would go, seen from this row.
    enum Kind {
        case none, before, after, takes
    }

    let mark: Kind
    /// True for the row that is moving.
    let moving: Bool

    func body(content: Content) -> some View {
        content
            .opacity(moving ? 0.3 : 1)
            .background { if mark == .takes { RoundedRectangle(cornerRadius: Radius.control, style: .continuous).fill(Color.sage.opacity(0.24)) } }
            .overlay(alignment: mark == .before ? .top : .bottom) {
                if mark == .before || mark == .after { Capsule().fill(Color.sageDeep).frame(height: 2).padding(.horizontal, Spacing.x4) }
            }
    }
}
