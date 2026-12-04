import SwiftUI
import UIKit

/// Chaavi: the vault's items on the field's ground, browsed by folder or searched across the whole vault, favorites first,
/// narrowed by kind or folder from one glass menu in the bar. Nothing secret is fetched until it is asked for: a tap on an
/// item asks for Face ID (or the passcode, as the system falls back) and opens it only on success, which then holds for five
/// minutes so its reveals and copies do not ask again; a cancelled, failed or unavailable Face ID each says so above the
/// list and the item stays closed. Copies stay on this device and clear after 90 seconds. Holding a row offers the same
/// smart copy, reveal, site, star and delete, a copy from there saying so briefly at the foot. The bar's plus makes a new
/// login or note.
struct ChaaviPage: View {
    let store: ChaaviStore
    /// True while the new item sheet is up; the bar's plus sets it.
    @Binding var creating: Bool

    @State private var query = ""
    /// Whether the search field is open; tied to its focus so the close button really closes it.
    @State private var searching = false
    /// Whether the search field has the keyboard.
    @FocusState private var searchFocused: Bool
    @State private var opened: ChaaviItem?
    /// The item whose sheet opens with its password revealed, from the hold menu.
    @State private var revealing: String?
    @State private var deleting: ChaaviItem?
    @State private var copied: String?
    @State private var copies = 0
    @State private var problem: String?
    @Environment(\.landscape) private var landscape

    var body: some View {
        HStack(spacing: 0) {
            ChaaviList(store: store, query: query, opened: opened, creating: $creating, deleting: $deleting, problem: problem, open: { open($0) }, perform: perform, reveal: { open($0, revealing: true) })
            if landscape, let item = opened {
                Divider()
                detail(item).frame(width: 360)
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
            detail(item)
        }
        .sheet(isPresented: $creating) {
            NewItemSheet(store: store)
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
        .pinnedLeadingTitle("Chaavi")
        .searchable(text: $query, isPresented: $searching, prompt: "Search Chaavi")
        .searchFocused($searchFocused)
        .searchToolbarBehavior(.minimize)
        .onChange(of: searching) { _, open in if !open { searchFocused = false } }
        .onChange(of: searchFocused) { _, focused in if !focused && query.isEmpty { searching = false } }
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
            DefaultToolbarItem(kind: .search, placement: .topBarTrailing)
        }
        .task(id: store.changes) { await store.load() }
    }

    private func detail(_ item: ChaaviItem) -> some View {
        ItemDetail(item: item, store: store, vault: store.vault, copy: clip, reveals: revealing == item.id, toggleFavorite: {
            Task { do { try await store.setFavorite(!(store.items.first { $0.id == item.id } ?? item).favorite, item) } catch { problem = error.localizedDescription } }
        }, delete: {
            opened = nil
            deleting = item
        })
    }

    /// Copies one value of an item for the hold menu: Face ID first for a secret, then a note that it is on the clipboard.
    private func perform(_ item: ChaaviItem, _ field: ChaaviCopyField) {
        Task {
            do {
                copy(try await store.value(of: field, in: item), "\(field.title) copied")
                problem = nil
            } catch {
                problem = error.localizedDescription
            }
        }
    }

    /// Asks Face ID, then opens `item` (with its password revealed when `revealing`); a refusal says why and opens nothing.
    private func open(_ item: ChaaviItem, revealing reveal: Bool = false) {
        Task {
            do {
                try await store.vault.reconfirm()
                problem = nil
                revealing = reveal ? item.id : nil
                opened = item
            } catch {
                problem = error.localizedDescription
            }
        }
    }

    /// Puts `value` on this device's clipboard, local only, for 90 seconds.
    private func clip(_ value: String) {
        UIPasteboard.general.setItems([[UIPasteboard.typeAutomatic: value]], options: [.localOnly: true, .expirationDate: Date.now.addingTimeInterval(90)])
    }

    /// Copies for a hold menu, where no field can answer in place: on the clipboard, and a brief note at the foot.
    private func copy(_ value: String, _ note: String) {
        clip(value)
        copies += 1
        copied = note
        Task {
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
            if copied == note { copied = nil }
        }
    }
}
