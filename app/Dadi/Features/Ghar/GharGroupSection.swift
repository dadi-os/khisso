import SwiftUI

/// GharGroupSection is one group of the house laid open: its card (name with its partial state, which opens the group's page,
/// its power button, and its brightness when it holds a dimmable light), then its devices as their own cards, the tag's grid
/// ending in its add card. The group's card is one HoldCell: a hold lifts it whole with the group's menu; a device's hold lifts just its own card, so no card sits in another. The open layout of
/// a house of few tags.
struct GharGroupSection: View {
    let store: GharStore
    let group: GharHouse.Group
    /// The pebble's diameter at the default text size.
    let pebble: CGFloat
    /// The light whose inspector is docked beside the page (landscape).
    var focused: GharDevice?
    let menu: [[HoldItem]]
    /// Opens the group's page.
    let openGroup: () -> Void
    let openDevice: (GharDevice) -> Void
    let addLights: (GharDevice.Tag) -> Void
    /// Opens the new tag sheet with the group's devices ticked; given for the devices with no tag.
    var tagThese: (() -> Void)?

    var body: some View {
        let summary = GharHouse.summarize(group.devices)
        VStack(alignment: .leading, spacing: GharHouse.Measure.beforeCards) {
            HoldCell(title: group.name, menu: menu) {
                VStack(alignment: .leading, spacing: Spacing.x2) {
                    HStack(spacing: Spacing.x3) {
                        Button(action: openGroup) {
                            SectionHeader(title: group.name, count: GharHouse.detail(summary), chevron: true) { EmptyView() }
                                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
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
                    if summary.dimmable {
                        LevelBar(summary: summary) { store.setLevel($0, GharHouse.lights(group.devices)) }
                            .transition(.opacity)
                    }
                }
                .padding(GharHouse.Measure.inset)
            }
            GharPebbles(store: store, devices: group.devices, tag: group.tag, focused: focused, pebble: pebble, open: openDevice, addLights: addLights, tagThese: group.tag == nil ? tagThese : nil)
        }
        .padding(.horizontal, -GharHouse.Measure.inset)
    }
}
