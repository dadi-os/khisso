import Foundation

/// What a drag in a workspace's list is over: a tab, a folder, or a tier of the workspace's root (its end).
enum WebDropTarget: Hashable, Sendable {
    case tab(String)
    case folder(String)
    case zone(pinned: Bool)
}

/// Which side of a row a drag is on.
enum WebDropEdge: Sendable {
    case before, after
}

/// What is being dragged in a workspace's list.
enum WebDragged: Hashable, Sendable {
    case tab(String)
    case folder(String)

    /// The text a drag carries for it, and what reads it back.
    var key: String {
        switch self {
        case .tab(let id): "tab:\(id)"
        case .folder(let id): "folder:\(id)"
        }
    }

    init?(key: String) {
        if key.hasPrefix("tab:") { self = .tab(String(key.dropFirst(4))) } else if key.hasPrefix("folder:") { self = .folder(String(key.dropFirst(7))) } else { return nil }
    }
}

/// What letting go of a drag over a target would do. It is Thaali's `planDrop` (src/features/web/sidebar/drag.ts) for
/// what the phone drags: a tab or a folder, inside one workspace.
enum WebDropPlan: Equatable, Sendable {
    /// The tab goes to `index` of a tier of the root, or of a folder's tabs (where the box keeps it pinned).
    case place(tab: String, pinned: Bool, folder: String?, index: Int)
    /// The folder goes to `index` of the pinned tier.
    case placeFolder(String, index: Int)
    /// The target cannot take it.
    case blocked

    /// Whether letting go does anything.
    var isDroppable: Bool { self != .blocked }
}

extension WebTree {
    /// The ids, in order, of one list of a workspace: a folder's tabs, or a tier of the root (the pinned tier holds the
    /// folders too).
    func section(of workspace: String, folder: String?, pinned: Bool) -> [String] {
        if let folder { return tabs(inFolder: folder).map(\.id) }
        return pinned ? pinnedEntries(in: workspace).map(\.id) : temporary(in: workspace).map(\.id)
    }

    /// Where `id` goes among `ids` once it is taken out, so that it sits before or after `target`.
    static func insertIndex(_ ids: [String], _ id: String, at target: String, _ edge: WebDropEdge) -> Int {
        let rest = ids.filter { $0 != id }
        guard let at = rest.firstIndex(of: target) else { return rest.count }
        return edge == .before ? at : at + 1
    }

    /// What dropping `dragged` on `edge` of `target` would do; nil when the target is no business of this drag, so
    /// nothing is marked. A tab lands in the folder and tier of the tab it is dropped on, at the end of a tier it is
    /// dropped on, or at the end of a folder it is dropped on. A tab leaving a folder stays pinned, so over the temporary
    /// tabs it lands at the end of the pinned tier. A tab that shows nothing yet is never pinned or put in a folder. A
    /// folder takes a place among the pinned tabs and folders.
    func planDrop(_ dragged: WebDragged, on target: WebDropTarget, _ edge: WebDropEdge) -> WebDropPlan? {
        switch dragged {
        case .tab(let id):
            guard let tab = tabs.first(where: { $0.id == id }) else { return nil }
            if workspaces.first(where: { $0.id == tab.workspaceId })?.isAgent == true { return .blocked }
            let leavesFolder = tab.folderId != nil
            func place(_ pinned: Bool, _ folder: String?, _ index: Int) -> WebDropPlan {
                tab.isNew && (pinned || folder != nil) ? .blocked : .place(tab: tab.id, pinned: pinned, folder: folder, index: index)
            }
            func end(_ pinned: Bool, _ folder: String?) -> Int { section(of: tab.workspaceId, folder: folder, pinned: pinned).filter { $0 != tab.id }.count }
            switch target {
            case .tab(let over):
                guard let over = tabs.first(where: { $0.id == over }), over.id != tab.id else { return nil }
                guard over.workspaceId == tab.workspaceId else { return .blocked }
                if leavesFolder && over.folderId == nil && !over.pinned { return place(true, nil, end(true, nil)) }
                let pinned = over.folderId != nil || over.pinned
                return place(pinned, over.folderId, Self.insertIndex(section(of: tab.workspaceId, folder: over.folderId, pinned: pinned), tab.id, at: over.id, edge))
            case .zone(let pinned):
                let tier = leavesFolder ? true : pinned
                return place(tier, nil, end(tier, nil))
            case .folder(let over):
                guard let folder = folders.first(where: { $0.id == over }) else { return nil }
                guard folder.workspaceId == tab.workspaceId else { return .blocked }
                return place(true, folder.id, end(true, folder.id))
            }
        case .folder(let id):
            guard let moving = folders.first(where: { $0.id == id }) else { return nil }
            let ids = section(of: moving.workspaceId, folder: nil, pinned: true)
            switch target {
            case .zone(let pinned):
                return pinned ? .placeFolder(moving.id, index: ids.filter { $0 != moving.id }.count) : .blocked
            case .folder(let over):
                guard over != moving.id, folders.contains(where: { $0.id == over && $0.workspaceId == moving.workspaceId }) else { return nil }
                return .placeFolder(moving.id, index: Self.insertIndex(ids, moving.id, at: over, edge))
            case .tab(let over):
                guard let over = tabs.first(where: { $0.id == over && $0.folderId == nil }), over.workspaceId == moving.workspaceId else { return nil }
                return over.pinned ? .placeFolder(moving.id, index: Self.insertIndex(ids, moving.id, at: over.id, edge)) : .blocked
            }
        }
    }
}
