import SwiftUI

/// The vault as an inset grouped list on the field's ground, with no header (the bar's menu says what it shows): the items,
/// favorites first (or by when each was last used). A tap opens an item (after Face ID), a hold lifts it with its menu, a swipe left deletes after asking.
/// Loading, an empty vault, no search match and an unreachable vault each have their own state.
struct ChaaviList: View {
    let store: ChaaviStore
    let query: String
    /// The item open beside the list in landscape, which its row shows as chosen.
    let opened: ChaaviItem?
    @Binding var creating: Bool
    @Binding var deleting: ChaaviItem?
    /// Why the last copy or Face ID failed; shown above the items.
    let problem: String?
    /// Opens an item, asking Face ID first.
    let open: (ChaaviItem) -> Void
    let perform: (ChaaviItem, ChaaviCopyField) -> Void
    /// Opens an item with its password revealed.
    let reveal: (ChaaviItem) -> Void

    @Environment(\.landscape) private var landscape
    @Environment(UndoLedger.self) private var undo
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var dynamicType

    var body: some View {
        let shown = Self.shown(store, query: query)
        List {
            if let message = problem ?? (shown.isEmpty ? nil : store.error) {
                ProblemLabel(message)
            }
            if !store.loaded && store.error == nil {
                // Light stand-in rows while the vault is read.
                Section {
                    ForEach(Self.placeholders) { ItemRow(item: $0).padding(.vertical, Spacing.x3).padding(.horizontal, Spacing.x4) }
                        .listRowInsets(EdgeInsets())
                        .redacted(reason: .placeholder)
                        .opacity(0.45)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            } else if !shown.isEmpty {
                Section {
                    ForEach(shown) { row($0) }
                }
            }
        }
        .listStyle(.insetGrouped)
        .listSectionMargins(.horizontal, Spacing.x5)
        // The first row sits a section's gap under the title, as Agents' and System's first cards do; the list's own top
        // margin is a grouped table's header room, which a list with no headers leaves as a blank band.
        .contentMargins(.top, Spacing.x4, for: .scrollContent)
        .scrollContentBackground(.hidden)
        .environment(\.defaultMinListHeaderHeight, 0)
        // Each row is its HoldCell's height, so the held card is the whole row, not a card inside a taller row.
        .environment(\.defaultMinListRowHeight, 0)
        .overlay { unavailable(shown).transition(.opacity) }
        .dadiAnimation(Motion.settle, value: shown)
    }

    private func row(_ item: ChaaviItem) -> some View {
        let menu = ItemMenu.sections(item, perform: { perform(item, $0) }, reveal: { reveal(item) }, openSite: { openURL($0) }, toggleFavorite: { favorite(item) }, delete: { deleting = item })
        return HoldCell(action: { open(item) }, corner: Radius.control, menu: menu) {
            ItemRow(item: item).padding(.vertical, Spacing.x3).padding(.horizontal, Spacing.x4)
        }
            .listRowInsets(EdgeInsets())
            .listRowBackground(Rectangle().fill(landscape && opened?.id == item.id ? AnyShapeStyle(Color(.systemGray5)) : AnyShapeStyle(.thinMaterial)))
            .swipeActions(edge: .trailing) {
                Button(role: .destructive) { deleting = item } label: { Label("Delete", systemImage: "trash") }
            }
    }

    /// The loading, empty, no-match and unreachable states, as the system draws them.
    @ViewBuilder
    private func unavailable(_ shown: [ChaaviItem]) -> some View {
        if !store.loaded && store.error == nil {
            EmptyView()
        } else if let error = store.error, store.items.isEmpty {
            ContentUnavailableView {
                Label("Chaavi could not be read", systemImage: "exclamationmark.triangle")
            } description: {
                Text(error)
            } actions: {
                Button("Try again") { Task { await store.load() } }.buttonStyle(.borderedProminent)
            }
        } else if shown.isEmpty && !query.isEmpty {
            ContentUnavailableView.search(text: query)
        } else if shown.isEmpty && store.items.isEmpty {
            ContentUnavailableView {
                Label("The vault is empty", systemImage: ChaaviTypeIcon.vault)
            } description: {
                Text("Logins and secure notes you save appear here.")
            } actions: {
                Button("New login or note") { creating = true }.buttonStyle(.borderedProminent)
            }
        } else if shown.isEmpty {
            ContentUnavailableView(store.kind == .all ? "Nothing in this folder" : "No \(store.kind.title.lowercased())", systemImage: ChaaviMenu.symbol(store.kind))
        }
    }

    private func favorite(_ item: ChaaviItem) {
        store.star(!item.favorite, item, undo: undo)
    }

    /// Seven rows of the right shape for the list to redact while the vault loads.
    private static let placeholders = (0..<7).map { ChaaviItem(id: "placeholder-\($0)", name: "Vault item name", type: "login", login: .init(username: "username@example.com", uris: [], hasPassword: true, hasTotp: false)) }

    /// Items matching the search across the vault, or the browsed folder's items of the chosen kind, in the list's one order: favorites first, then by name.
    static func shown(_ store: ChaaviStore, query: String) -> [ChaaviItem] {
        let needle = query.trimmingCharacters(in: .whitespaces).lowercased()
        let base = needle.isEmpty
            ? (store.kind == .all ? FolderTree.items(in: store.scope, folders: store.folders, items: store.items) : store.items.filter(store.kind.holds))
            : store.items
        let matching = base.filter { item in
            needle.isEmpty || item.name.lowercased().contains(needle)
                || (item.login?.username?.lowercased().contains(needle) ?? false)
                || (item.host?.lowercased().contains(needle) ?? false)
        }
        return matching.sorted { ($0.favorite ? 0 : 1, $0.name.lowercased()) < ($1.favorite ? 0 : 1, $1.name.lowercased()) }
    }
}
