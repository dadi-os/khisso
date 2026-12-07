import SwiftUI

/// GharGroupRow is one group of the house as a compact glass card: its name and partial state, a few of its devices as small
/// pebbles, and its power button. A tap pushes the group's page; a hold lifts the card itself (the
/// HoldCell's card is the glass card's own shape, so nothing sits in it) with the group's menu. The list layout of a house of
/// many tags.
struct GharGroupRow: View {
    let store: GharStore
    let group: GharHouse.Group
    let menu: [[HoldItem]]
    let openGroup: () -> Void

    /// The most small pebbles a row shows before it counts the rest.
    private static let shown = 4

    @ScaledMetric(relativeTo: .body) private var pebble: CGFloat = 26
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let summary = GharHouse.summarize(group.devices)
        HoldCell(title: group.name, menu: menu) {
            HStack(spacing: Spacing.x3) {
                Button(action: openGroup) {
                    HStack(spacing: Spacing.x3) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(group.name).font(.headline).foregroundStyle(.primary).lineLimit(2)
                            Text(GharHouse.detail(summary)).font(.subheadline).foregroundStyle(.secondary).monospacedDigit().contentTransition(.numericText())
                        }
                        Spacer(minLength: 0)
                        if !typeSize.isAccessibilitySize { pebbles }
                    }
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(group.name)
                .accessibilityValue(GharHouse.detail(summary))
                .accessibilityHint("Opens \(group.name). Hold for its menu.")
                if summary.power != nil {
                    GharPowerButton(summary: summary, name: group.name) { store.switchGroup(group.devices) }
                }
            }
            .padding(.leading, Spacing.x4)
            .padding(.trailing, Spacing.x3)
            .padding(.vertical, Spacing.x3)
            .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
            .glassEffect(.regular, in: RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
            .contentShape(.rect)
        }
    }

    /// A few of the group's devices as small pebbles, display only, and how many more there are.
    private var pebbles: some View {
        HStack(spacing: -Spacing.x1) {
            ForEach(group.devices.prefix(Self.shown)) { device in
                LightPebble(device: device, size: pebble, named: false)
            }
            if group.devices.count > Self.shown {
                Text("+\(group.devices.count - Self.shown)").font(.caption.weight(.semibold)).foregroundStyle(.secondary).padding(.leading, Spacing.x2)
            }
        }
        .accessibilityHidden(true)
    }
}
