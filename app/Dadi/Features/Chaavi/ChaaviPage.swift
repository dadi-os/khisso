import LocalAuthentication
import SwiftUI
import UIKit

/// Chaavi: the vault's logins and notes, browsed by folder or searched across
/// the whole vault, favorites first, narrowed by kind from the bar's menu.
/// Nothing secret is fetched until it is asked for: copying or revealing a
/// password or code asks for Face ID or Touch ID, which then holds for five
/// minutes. Copies stay on this device and clear after 90 seconds. Swipe a
/// row right to copy its password, left to delete it (after asking); hold it
/// for its menu. The bar's plus makes a new login or note.
struct ChaaviPage: View {
    let store: ChaaviStore
    /// True while the new item sheet is up; the bar's plus sets it.
    @Binding var creating: Bool

    @State private var query = ""
    @State private var opened: ChaaviItem?
    @State private var deleting: ChaaviItem?
    @State private var copied: String?
    @State private var copies = 0
    @Environment(\.openURL) private var openURL
    @Environment(\.landscape) private var landscape

    var body: some View {
        HStack(spacing: 0) {
            list
            if landscape, let item = opened {
                Divider()
                ItemDetail(item: item, store: store, vault: store.vault, copy: copy)
                    .frame(width: 360)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .animation(Motion.settle, value: opened?.id)
        .overlay(alignment: .bottom) {
            if let copied {
                Label(copied, systemImage: "checkmark.circle.fill")
                    .font(.callout.weight(.semibold))
                    .padding(.horizontal, Spacing.x4)
                    .padding(.vertical, Spacing.x3)
                    .glassEffect(.regular, in: .capsule)
                    .padding(.bottom, Spacing.x6)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(Motion.snap, value: copied)
        .sensoryFeedback(.done, trigger: copies)
        .refreshable { await store.load() }
        .sheet(item: Binding(get: { landscape ? nil : opened }, set: { opened = $0 })) { item in
            ItemDetail(item: item, store: store, vault: store.vault, copy: copy)
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $creating) {
            NewItemSheet(store: store)
                .presentationDetents([.large])
        }
        .confirmationDialog("Delete this item?", isPresented: Binding { deleting != nil } set: { if !$0 { deleting = nil } }, titleVisibility: .visible, presenting: deleting) { item in
            Button("Delete \(item.name)", role: .destructive) {
                deleting = nil
                Task {
                    do {
                        try await store.delete(item)
                    } catch {
                        store.error = "Couldn't delete \(item.name): \(error.localizedDescription)"
                    }
                }
            }
        } message: { _ in
            Text("It goes from Chaavi on every device, and from the agents it is shared with.")
        }
        .navigationTitle(title)
        .toolbarTitleMenu { pathMenu }
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search Chaavi")
        .searchSuggestions {
            ForEach(store.typesHeld, id: \.self) { type in
                Button { query = ""; withAnimation(Motion.settle) { (store.kind, store.scope) = (.type(type), nil) } } label: {
                    Label(ChaaviItem.kindPlural(type), systemImage: ChaaviTypeIcon.symbol(type))
                }
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                ChaaviMenu(store: store) { kind, scope in
                    withAnimation(Motion.settle) { (store.kind, store.scope) = (kind, scope) }
                    opened = nil
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { creating = true } label: { Label("New login or note", systemImage: "plus") }
            }
        }
        .task(id: store.changes) { await store.load() }
    }

    /// The folders and items as an inset grouped list, as Passwords lists a group: folder rows that open the folder, then the
    /// items, favorites first. Swipe right copies a password, swipe left deletes after asking, holding opens the menu.
    private var list: some View {
        List {
            if let error = store.error {
                ProblemLabel(error)
            }
            if query.isEmpty && store.kind == .all {
                let folders = FolderTree.children(of: store.scope, folders: store.folders, items: store.items)
                if !folders.isEmpty {
                    Section {
                        ForEach(folders) { folder in
                            Button { withAnimation(Motion.settle) { store.scope = folder.path } } label: {
                                LabeledContent {
                                    HStack(spacing: Spacing.x2) {
                                        Text("\(folder.count)").monospacedDigit()
                                        Image(systemName: "chevron.forward").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                                    }
                                } label: {
                                    Label {
                                        Text(folder.name).foregroundStyle(Color.primary)
                                    } icon: {
                                        Image(systemName: "folder")
                                    }
                                }
                            }
                        }
                    }
                }
            }
            Section {
                ForEach(shown) { item in
                    Button { opened = item } label: {
                        ItemRow(item: item, copy: { copyPassword(item) })
                    }
                    .listRowBackground(landscape && opened?.id == item.id ? Color(.systemGray5) : nil)
                    .swipeActions(edge: .leading) {
                        if item.login?.hasPassword == true {
                            Button { copyPassword(item) } label: { Label("Copy password", systemImage: "key.fill") }
                                .tint(.sageDeep)
                        }
                    }
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) { deleting = item } label: { Label("Delete", systemImage: "trash") }
                    }
                    .contextMenu { menu(item) }
                }
            }
        }
        .listStyle(.insetGrouped)
        .overlay {
            PhasePlaceholder(phase: LoadPhase(loaded: store.loaded, error: store.error, isEmpty: shown.isEmpty), rows: 7, emptyTitle: emptyTitle, emptyDetail: emptyDetail, emptySymbol: query.isEmpty ? ChaaviTypeIcon.vault : "magnifyingglass")
        }
        .animation(Motion.settle, value: shown)
        .animation(Motion.settle, value: store.kind)
    }

    /// The bar's title: the kind the menu narrowed to, else the open folder, else Chaavi.
    private var title: String {
        if store.kind != .all { return store.kind.title }
        return store.scope.flatMap { $0.split(separator: FolderTree.separator).last.map(String.init) } ?? "Chaavi"
    }

    /// The title's menu, as Files shows a folder's path: each folder above the open one, and the whole vault.
    @ViewBuilder
    private var pathMenu: some View {
        if store.kind != .all {
            Button("Show all", systemImage: ChaaviTypeIcon.vault) { withAnimation(Motion.settle) { store.kind = .all } }
        }
        if let scope = store.scope {
            ForEach(FolderTree.ancestors(of: scope), id: \.path) { folder in
                Button(folder.name, systemImage: "folder") {
                    withAnimation(Motion.settle) { store.scope = folder.path }
                }
            }
            Button("Chaavi", systemImage: ChaaviTypeIcon.vault) { withAnimation(Motion.settle) { store.scope = nil } }
        }
    }

    private var emptyTitle: String {
        if !query.isEmpty { return "No matches" }
        return store.kind == .all ? "The vault is empty" : "No \(store.kind.title.lowercased())"
    }

    private var emptyDetail: String {
        if !query.isEmpty { return "Nothing in Chaavi matches \u{201C}\(query)\u{201D}." }
        return "Tap the plus to add a login or a note."
    }

    /// Items matching the search across the vault, or the browsed folder's
    /// items of the chosen kind, favorites first, then by name.
    private var shown: [ChaaviItem] {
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

    /// An item's long-press menu.
    @ViewBuilder
    private func menu(_ item: ChaaviItem) -> some View {
        if let username = item.login?.username {
            Button { copy(username, "Username copied") } label: { Label("Copy username", systemImage: "person") }
        }
        if item.login?.hasPassword == true {
            Button { copyPassword(item) } label: { Label("Copy password", systemImage: "key") }
        }
        if let host = item.host, let url = URL(string: "https://\(host)") {
            Button { openURL(url) } label: { Label("Open \(host)", systemImage: "safari") }
        }
        Button {
            Task {
                do {
                    try await store.setFavorite(!item.favorite, item)
                } catch {
                    store.error = error.localizedDescription
                }
            }
        } label: {
            Label(item.favorite ? "Remove from favorites" : "Add to favorites", systemImage: item.favorite ? "star.slash" : "star")
        }
        Divider()
        Button(role: .destructive) { deleting = item } label: { Label("Delete", systemImage: "trash") }
    }

    private func copyPassword(_ item: ChaaviItem) {
        Task {
            do {
                try await store.vault.unlock()
                copy(try await store.reveal("password", of: item.id), "Password copied")
            } catch {
                store.error = error.localizedDescription
            }
        }
    }

    /// Puts `value` on this device's clipboard for 90 seconds and says so.
    private func copy(_ value: String, _ note: String) {
        UIPasteboard.general.setItems([[UIPasteboard.typeAutomatic: value]], options: [.localOnly: true, .expirationDate: Date.now.addingTimeInterval(90)])
        copies += 1
        copied = note
        Task {
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
            if copied == note { copied = nil }
        }
    }
}
