import SwiftUI

/// The vault as an inset grouped list on the field's ground: a header with the open scope's name, how many items it holds and
/// the Face ID gate, then the items, favorites first. A tap opens an item, a hold opens its menu, a swipe left deletes after
/// asking. Loading, an empty vault, no search match and an unreachable vault each have their own state.
struct ChaaviList: View {
    let store: ChaaviStore
    let query: String
    @Binding var opened: ChaaviItem?
    @Binding var creating: Bool
    @Binding var deleting: ChaaviItem?
    /// Why the last copy or unlock failed; shown above the items.
    let problem: String?
    let perform: (ChaaviItem, ChaaviCopyField) -> Void
    let reveal: (ChaaviItem) -> Void
    let unlock: () -> Void

    @Environment(\.landscape) private var landscape
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var dynamicType

    var body: some View {
        let shown = Self.shown(store, query: query)
        List {
            if let message = problem ?? (shown.isEmpty ? nil : store.error) {
                ProblemLabel(message)
            }
            if !store.loaded && store.error == nil {
                // Only the rows stand in while the vault is read: the header and its Face ID gate are real from the first
                // frame (redacting the whole section drew them as dark blocks until the list arrived), and the stand-in rows
                // are light.
                header(count: nil)
                Section {
                    ForEach(Self.placeholders) { ItemRow(item: $0) }
                        .redacted(reason: .placeholder)
                        .opacity(0.45)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            } else if !shown.isEmpty {
                header(count: shown.count)
                Section {
                    ForEach(shown) { row($0) }
                }
            }
        }
        .listStyle(.insetGrouped)
        .listSectionMargins(.horizontal, Spacing.x5)
        .scrollContentBackground(.hidden)
        .environment(\.defaultMinListHeaderHeight, 0)
        .contentMargins(.top, 0, for: .scrollContent)
        .overlay { unavailable(shown) }
        .animation(Motion.settle, value: shown)
    }

    private func row(_ item: ChaaviItem) -> some View {
        let menu = ItemMenu(item: item, perform: { perform(item, $0) }, reveal: { reveal(item) }, openSite: { openURL($0) }, toggleFavorite: { favorite(item) }, delete: { deleting = item })
        return Button { opened = item } label: { ItemRow(item: item) }
            .listRowBackground(Rectangle().fill(landscape && opened?.id == item.id ? AnyShapeStyle(Color(.systemGray5)) : AnyShapeStyle(.thinMaterial)))
            .swipeActions(edge: .trailing) {
                Button(role: .destructive) { deleting = item } label: { Label("Delete", systemImage: "trash") }
            }
            .contextMenu { menu } preview: {
                ItemRow(item: item).padding(Spacing.x4).frame(width: 320, alignment: .leading)
            }
    }

    /// The scope's name with how many items it lists, and the gate: exactly the shared SectionHeader, as its own clear
    /// section before the items rather than in a Section's header slot (which styles what it holds as a list header: its
    /// own case, colour and insets, so "All items" did not read like Agents' "Idle"). It sits on Agents' 28 pt edge: the
    /// list's 20 pt margin and 8 pt in.
    private func header(count: Int?) -> some View {
        Section {
            SectionHeader(title: query.isEmpty ? (ChaaviMenu.narrowing(store) ?? "All items") : "Results", count: count.map { "\($0)" }) {
                VaultGate(vault: store.vault, unlock: unlock)
            }
            .padding(.horizontal, Spacing.x2)
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
        }
        .listSectionSpacing(0)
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
        Task {
            do { try await store.setFavorite(!item.favorite, item) } catch { store.error = error.localizedDescription }
        }
    }

    /// Seven rows of the right shape for the list to redact while the vault loads.
    private static let placeholders = (0..<7).map { ChaaviItem(id: "placeholder-\($0)", name: "Vault item name", type: "login", login: .init(username: "username@example.com", uris: [], hasPassword: true, hasTotp: false)) }

    /// Items matching the search across the vault, or the browsed folder's items of the chosen kind, favorites first, then by name.
    static func shown(_ store: ChaaviStore, query: String) -> [ChaaviItem] {
        let needle = query.trimmingCharacters(in: .whitespaces).lowercased()
        let base = needle.isEmpty
            ? (store.kind == .all ? FolderTree.items(in: store.scope, folders: store.folders, items: store.items) : store.items.filter(store.kind.holds))
            : store.items
        return base
            .filter { item in
                needle.isEmpty || item.name.lowercased().contains(needle)
                    || (item.login?.username?.lowercased().contains(needle) ?? false)
                    || (item.host?.lowercased().contains(needle) ?? false)
            }
            .sorted { ($0.favorite ? 0 : 1, $0.name.lowercased()) < ($1.favorite ? 0 : 1, $1.name.lowercased()) }
    }
}
