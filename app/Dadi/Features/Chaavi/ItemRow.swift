import SwiftUI

/// One vault item as a list row, as Passwords lists them: its type's tile (a star when it is a favorite), its name, and one
/// line of metadata (`ChaaviItem.summary`), then the age of its last use at the trailing edge, faint once it has gone stale or never been used: never a secret and never a copy button. Tapping the row opens the item; holding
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
                    Text(line).font(.subtext).foregroundStyle(.inkMuted).lineLimit(1).truncationMode(.middle)
                }
            }
            Spacer(minLength: Spacing.x2)
            Text(item.usedAge()).font(.meta).foregroundStyle(item.isStale() ? AnyShapeStyle(.inkFaint) : AnyShapeStyle(.inkMuted)).monospacedDigit().accessibilityLabel(item.lastUsed.map { _ in "Last used \(RelativeAge.spoken(item.usedAge()))" } ?? "Never used")
        }
        .contentShape(.rect)
    }
}
