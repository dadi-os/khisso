import SwiftUI

/// Chaavi in landscape, for finding an item and copying from it: the items of the vault under one row of a Vault control (kinds,
/// folders and the lock, as a lifted menu) and the search field, with the shared breadcrumb once a folder is chosen, and the
/// opened item's detail docked on the trailing side in place of the sheet. With nothing open the items run in two columns; a
/// secret in the detail still asks for Face ID.
struct ChaaviLandscape<Menu: View>: View {
    let store: ChaaviStore
    @Binding var query: String
    /// The item whose detail is open.
    @Binding var opened: ChaaviItem?
    /// The items the search and the folder narrow the vault to, in order.
    let shown: [ChaaviItem]
    let loading: LoadPhase
    let emptyTitle: String
    let emptyDetail: String
    /// Copies an item's password after Face ID.
    let copyPassword: (ChaaviItem) -> Void
    /// Copies a value of the open item, saying what was copied.
    let copy: (String, String) -> Void
    /// Asks to delete an item.
    let delete: (ChaaviItem) -> Void
    /// An item's long-press menu.
    @ViewBuilder let menu: (ChaaviItem) -> Menu

    var body: some View {
        HStack(spacing: 0) {
            items.frame(maxWidth: .infinity)
            if opened != nil {
                Rectangle().fill(.rule).frame(width: 1)
                detail.frame(width: 320).transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .animation(Motion.settle, value: opened?.id)
        .denseDynamicType()
    }

    private var items: some View {
        VStack(spacing: Spacing.x2) {
            HStack(spacing: Spacing.x2) {
                vault
                SearchField(prompt: "Search Chaavi", text: $query)
            }
            if query.isEmpty && store.kind == .all && store.scope != nil {
                Breadcrumb(steps: FolderTree.steps(path: store.scope) { path in
                    withAnimation(Motion.settle) { store.scope = path }
                }, label: "Folder path")
            }
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Spacing.x3, alignment: .top), count: opened == nil ? 2 : 1), alignment: .leading, spacing: Spacing.x1) {
                    if let error = store.error { ProblemLabel(error, font: .callout) }
                    ForEach(shown) { item in
                        ItemRow(item: item, icons: store.icons, copy: { copyPassword(item) })
                            .padding(.horizontal, Spacing.x2)
                            .background(opened?.id == item.id ? Color.sage.opacity(0.16) : .clear, in: .rect(cornerRadius: Radius.card, style: .continuous))
                            .onTapGesture { opened = item }
                            .modifier(ItemSwipe(copyable: item.login?.hasPassword == true, copy: { copyPassword(item) }, delete: { delete(item) }))
                            .contentShape(.contextMenuPreview, .rect(cornerRadius: Radius.card, style: .continuous))
                            .contextMenu { menu(item) }
                            .accessibilityAddTraits(opened?.id == item.id ? .isSelected : [])
                    }
                }
                PhasePlaceholder(phase: loading, rows: 4, emptyTitle: emptyTitle, emptyDetail: emptyDetail)
                    .animation(Motion.settle, value: shown)
            }
            .scrollIndicators(.hidden)
            .contentMargins(.bottom, Spacing.x2, for: .scrollContent)
        }
        .padding(.horizontal, Spacing.x4)
        .padding(.top, Spacing.x1)
    }

    /// The control that says which part of the vault is shown and opens its kinds, its folders and the lock.
    private var vault: some View {
        SwiftUI.Menu {
            vaultChoices
        } label: {
            Label(vaultName, systemImage: store.kind == .all ? "lock" : store.kind.symbol)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .frame(minHeight: 36)
        }
        .buttonStyle(.glass)
        .fixedSize()
        .accessibilityLabel("Vault: \(vaultName)")
    }

    /// The vault menu's kinds with items, its top folders and the lock.
    @ViewBuilder
    private var vaultChoices: some View {
        ForEach(ChaaviStore.Kind.allCases.filter { $0 == .all || store.count($0) > 0 }, id: \.self) { kind in
            Button { choose(kind, nil) } label: { Label("\(kind.rawValue)  \(store.count(kind))", systemImage: kind.symbol) }
        }
        ForEach(FolderTree.children(of: nil, folders: store.folders, items: store.items)) { folder in
            Button { choose(.all, folder.path) } label: { Label("\(folder.name)  \(folder.count)", systemImage: "folder") }
        }
        Button { store.vault.lock() } label: { Label(store.vault.isOpen ? "Lock now" : "Locked", systemImage: store.vault.isOpen ? "lock.open" : "lock") }
    }

    private var vaultName: String {
        if store.kind != .all { return store.kind.rawValue }
        return store.scope.flatMap { $0.split(separator: FolderTree.separator).last.map(String.init) } ?? "Vault"
    }

    private func choose(_ kind: ChaaviStore.Kind, _ scope: String?) {
        withAnimation(Motion.settle) { (store.kind, store.scope) = (kind, scope) }
        opened = nil
    }

    @ViewBuilder private var detail: some View {
        if let item = opened {
            ItemDetail(item: item, store: store, vault: store.vault, copy: copy) { path in
                opened = nil
                withAnimation(Motion.settle) { store.scope = path }
            }
            .id(item.id)
            .overlay(alignment: .topTrailing) {
                Button { opened = nil } label: {
                    Image(systemName: "xmark").font(.footnote.weight(.bold)).foregroundStyle(.inkMuted).frame(width: 44, height: 44).contentShape(.circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close the item")
            }
        }
    }
}
