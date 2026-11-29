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
        Group {
            if landscape {
                ChaaviLandscape(store: store, query: $query, opened: $opened, shown: shown, loading: LoadPhase(loaded: store.loaded, error: store.error, isEmpty: shown.isEmpty), emptyTitle: emptyTitle, emptyDetail: emptyDetail, copyPassword: copyPassword(_:), copy: copy, delete: { deleting = $0 }, menu: menu(_:))
            } else {
                portrait
            }
        }
        .overlay(alignment: .bottom) {
            if let copied {
                Label(copied, systemImage: "checkmark.circle.fill")
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(.ink)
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
            ItemDetail(item: item, store: store, vault: store.vault, copy: copy) { path in
                opened = nil
                withAnimation(Motion.settle) { store.scope = path }
            }
                .sheetSurface()
        }
        .sheet(isPresented: $creating) {
            NewItemSheet(store: store)
                .presentationDetents([.large])
                .presentationBackground(Color.boneRaised)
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
        .navigationTitle("Chaavi")
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search Chaavi")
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

    /// The page in portrait: the search field over the folders and items in one scroll.
    private var portrait: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Spacing.x2) {
                if let error = store.error {
                    ProblemLabel(error, font: .callout)
                }
                if store.kind != .all && query.isEmpty {
                    kindHeader
                }
                PhasePlaceholder(phase: LoadPhase(loaded: store.loaded, error: store.error, isEmpty: shown.isEmpty), rows: 7, emptyTitle: emptyTitle, emptyDetail: emptyDetail)
                if query.isEmpty && store.kind == .all {
                    if store.scope != nil {
                        Breadcrumb(steps: FolderTree.steps(path: store.scope) { path in
                            withAnimation(Motion.settle) { store.scope = path }
                        }, label: "Folder path")
                    }
                    ForEach(FolderTree.children(of: store.scope, folders: store.folders, items: store.items)) { folder in
                        Button { withAnimation(Motion.settle) { store.scope = folder.path } } label: {
                            HStack(spacing: Spacing.x3) {
                                Image(systemName: "folder.fill")
                                    .font(.body)
                                    .foregroundStyle(.sageDeep)
                                    .frame(width: 42, height: 42)
                                    .background(.sage.opacity(0.14), in: .rect(cornerRadius: Radius.chip, style: .continuous))
                                Text(folder.name).font(.body.weight(.semibold)).foregroundStyle(.ink)
                                Spacer()
                                Text("\(folder.count)").font(.footnote.monospacedDigit()).foregroundStyle(.inkFaint)
                                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.inkFaint)
                            }
                            .padding(Spacing.x3)
                            .background(.boneRaised.opacity(0.7), in: .rect(cornerRadius: 18, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                ForEach(shown) { item in
                    ItemRow(item: item, icons: store.icons, copy: { copyPassword(item) })
                        .onTapGesture { opened = item }
                        .modifier(ItemSwipe(copyable: item.login?.hasPassword == true, copy: { copyPassword(item) }, delete: { deleting = item }))
                        .contentShape(.contextMenuPreview, .rect(cornerRadius: Radius.card, style: .continuous))
                        .contextMenu { menu(item) }
                        .transition(.opacity)
                }
            }
            .padding(.horizontal, Spacing.x5)
            .padding(.bottom, 40)
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
            .animation(Motion.settle, value: shown)
            .animation(Motion.settle, value: store.kind)
        }
    }

    /// The kind the menu narrowed to, with a way back to everything.
    private var kindHeader: some View {
        HStack {
            Label(store.kind.rawValue, systemImage: store.kind.symbol)
                .font(.headline)
                .foregroundStyle(.ink)
            Spacer()
            Button("Show all") { withAnimation(Motion.settle) { store.kind = .all } }
                .font(.subheadline.weight(.semibold))
                .tint(.sageDeep)
        }
        .padding(.vertical, Spacing.x1)
    }

    private var emptyTitle: String {
        if !query.isEmpty { return "No matches" }
        return store.kind == .all ? "The vault is empty" : "No \(store.kind.rawValue.lowercased())"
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
