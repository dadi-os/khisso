import SwiftUI

/// One vault item as a list row, as Passwords lists them: its type's tile (a star when it is a favorite), its name, and one
/// line of metadata (`ChaaviItem.summary`): never a secret and never a copy button. Tapping the row opens the item; holding
/// it opens its menu.
struct ItemRow: View {
    let item: ChaaviItem

    var body: some View {
        HStack(spacing: Spacing.x3) {
            ChaaviTypeTile(type: item.type)
                .overlay(alignment: .topTrailing) {
                    if item.favorite {
                        Image(systemName: "star.fill").font(.caption2).foregroundStyle(.clay).offset(x: 4, y: -4)
                    }
                }
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name).foregroundStyle(Color.primary).lineLimit(2)
                if let line = item.summary() {
                    Text(line).font(.subheadline).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                }
            }
            Spacer(minLength: 0)
        }
        .contentShape(.rect)
    }
}
