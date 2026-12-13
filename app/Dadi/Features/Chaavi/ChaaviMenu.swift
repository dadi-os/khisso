import SwiftUI

/// Chaavi's one glass menu in the navigation bar: what the page shows and in what order (by name, most recently used, longest unused). The vault by kind with counts (all, favorites, logins,
/// notes, the rest), then the folders, each one that holds folders a submenu that opens it or goes deeper. While a kind or a
/// folder narrows the page the button turns prominent and names it. The lock is not here: it is the gate beside the list's title.
struct ChaaviMenu: View {
    let store: ChaaviStore
    /// Narrows the page to a kind, or opens a folder.
    let choose: (ChaaviStore.Kind, String?) -> Void

    /// The symbol a kind shows: the vault's, a star, or its type's from the one table.
    static func symbol(_ kind: ChaaviStore.Kind) -> String {
        switch kind {
        case .all: ChaaviTypeIcon.vault
        case .favorites: "star"
        case .type(let type): ChaaviTypeIcon.symbol(type)
        }
    }

    /// The name of what narrows the page: the kind, else the open folder's name; nil while it shows everything.
    static func narrowing(_ store: ChaaviStore) -> String? {
        if store.kind != .all { return store.kind.title }
        return store.scope.flatMap { $0.split(separator: FolderTree.separator).last.map(String.init) }
    }

    var body: some View {
        GlassMenu(title: "Vault", symbol: "line.3.horizontal.decrease", active: Self.narrowing(store) ?? (store.order == .name ? nil : store.order.title)) {
            Section("Order") {
                ForEach(ChaaviStore.Order.allCases, id: \.self) { order in
                    Toggle(isOn: Binding { store.order == order } set: { _ in withAnimation(Motion.settle) { store.order = order } }) {
                        Label(order.title, systemImage: order.symbol)
                    }
                }
            }
            Section {
                ForEach([ChaaviStore.Kind.all, .favorites] + store.typesHeld.map(ChaaviStore.Kind.type), id: \.self) { kind in
                    Toggle(isOn: Binding { store.kind == kind && (kind != .all || store.scope == nil) } set: { _ in choose(kind, nil) }) {
                        Label(kind.title, systemImage: Self.symbol(kind))
                        Text("\(store.count(kind))")
                    }
                }
            }
            let folders = FolderTree.children(of: nil, folders: store.folders, items: store.items)
            if !folders.isEmpty {
                Section("Folders") {
                    FolderMenuItems(store: store, folders: folders, open: { choose(.all, $0) })
                }
            }
        }
    }
}

/// The folders of one level as menu items: a folder with folders under it is a submenu that opens it first, a leaf opens it.
private struct FolderMenuItems: View {
    let store: ChaaviStore
    let folders: [FolderTree.Child]
    let open: (String) -> Void

    var body: some View {
        ForEach(folders) { folder in
            let below = FolderTree.children(of: folder.path, folders: store.folders, items: store.items)
            if below.isEmpty {
                Button { open(folder.path) } label: {
                    Label(folder.name, systemImage: "folder")
                    Text("\(folder.count)")
                }
            } else {
                Menu {
                    Button { open(folder.path) } label: {
                        Label("All in \(folder.name)", systemImage: "folder")
                        Text("\(folder.count)")
                    }
                    FolderMenuItems(store: store, folders: below, open: open)
                } label: {
                    Label(folder.name, systemImage: "folder")
                }
            }
        }
    }
}
