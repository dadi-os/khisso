import SwiftUI

/// Chaavi's menu in the navigation bar: the vault by kind with counts (all, favorites, logins, notes, the rest), the top
/// folders, and the lock, which says whether Face ID is holding Chaavi open and makes the next secret ask again.
struct ChaaviMenu: View {
    let store: ChaaviStore
    /// Narrows the page to a kind, or opens a folder.
    let choose: (ChaaviStore.Kind, String?) -> Void

    @State private var locked = 0

    var body: some View {
        Menu {
            Section("Kinds") {
                ForEach(ChaaviStore.Kind.allCases.filter { $0 == .all || store.count($0) > 0 }, id: \.self) { kind in
                    Toggle(isOn: Binding { store.kind == kind && (kind != .all || store.scope == nil) } set: { _ in choose(kind, nil) }) {
                        Label(kind.rawValue, systemImage: kind.symbol)
                        Text("\(store.count(kind))")
                    }
                }
            }
            let folders = FolderTree.children(of: nil, folders: store.folders, items: store.items)
            if !folders.isEmpty {
                Section("Folders") {
                    ForEach(folders) { folder in
                        Button { choose(.all, folder.path) } label: {
                            Label(folder.name, systemImage: "folder")
                            Text("\(folder.count)")
                        }
                    }
                }
            }
            Section {
                Button {
                    store.vault.lock()
                    locked += 1
                } label: {
                    Label(store.vault.isOpen ? "Lock now" : "Locked", systemImage: store.vault.isOpen ? "lock.open" : "lock")
                    Text(store.vault.isOpen ? "Face ID is holding Chaavi open" : "Face ID asks before any secret")
                }
                .disabled(!store.vault.isOpen)
            }
        } label: {
            Label("Vault", systemImage: store.kind == .all && store.scope == nil ? "line.3.horizontal.decrease" : "line.3.horizontal.decrease.circle.fill")
        }
        .sensoryFeedback(.press, trigger: locked)
    }
}
