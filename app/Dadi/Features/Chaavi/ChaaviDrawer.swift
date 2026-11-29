import SwiftUI

/// Chaavi's drawer: the vault by kind with counts (all, favorites, logins,
/// notes, the rest), the top folders, and the lock: whether Face ID is
/// holding open now, with Lock now to make the next secret ask again.
struct ChaaviDrawer: View {
    let store: ChaaviStore
    /// Narrows the page to a kind, or opens a folder, and closes the drawer.
    let choose: (ChaaviStore.Kind, String?) -> Void

    @State private var locked = 0

    var body: some View {
        let folders = FolderTree.children(of: nil, folders: store.folders, items: store.items)
        VStack(alignment: .leading, spacing: Spacing.x4) {
            VStack(alignment: .leading, spacing: 2) {
                heading("KINDS")
                ForEach(ChaaviStore.Kind.allCases, id: \.self) { kind in
                    let count = store.count(kind)
                    if kind == .all || count > 0 {
                        DrawerRow(title: kind.rawValue, symbol: kind.symbol, detail: "\(count)", current: store.kind == kind && (kind != .all || store.scope == nil)) {
                            choose(kind, nil)
                        }
                    }
                }
            }
            if !folders.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    heading("FOLDERS")
                    ForEach(folders) { folder in
                        DrawerRow(title: folder.name, symbol: "folder", detail: "\(folder.count)", current: store.kind == .all && store.scope.map { FolderTree.isWithin($0, folder.path) } == true) {
                            choose(.all, folder.path)
                        }
                    }
                }
            }
            Button {
                store.vault.lock()
                locked += 1
            } label: {
                HStack(spacing: Spacing.x3) {
                    Image(systemName: store.vault.isOpen ? "lock.open.fill" : "lock.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.sageDeep)
                        .frame(width: 32, height: 32)
                        .background(.sage.opacity(0.2), in: .circle)
                        .contentTransition(.symbolEffect(.replace))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(store.vault.isOpen ? "Lock now" : "Locked").font(.body.weight(.semibold)).foregroundStyle(.ink)
                        Text(store.vault.isOpen ? "Face ID is holding Chaavi open" : "Face ID asks before any secret")
                            .font(.footnote)
                            .foregroundStyle(.inkMuted)
                    }
                    Spacer()
                }
                .padding(Spacing.x2)
                .background(.sage.opacity(0.14), in: .rect(cornerRadius: Radius.card, style: .continuous))
                .contentShape(.rect(cornerRadius: Radius.card))
            }
            .buttonStyle(.plain)
            .disabled(!store.vault.isOpen)
        }
        .padding(.horizontal, Spacing.x3)
        .animation(Motion.snap, value: store.vault.isOpen)
        .sensoryFeedback(.press, trigger: locked)
    }

    private func heading(_ text: String) -> some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .tracking(1.4)
            .foregroundStyle(.inkFaint)
            .padding(.horizontal, Spacing.x1)
            .padding(.bottom, Spacing.x1)
    }
}
