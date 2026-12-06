import SwiftUI

/// GharGroupSection is one group of the house laid open: its head (name, partial state, power), the group's brightness when it
/// holds a dimmable light, and its devices as pebbles, the tag's grid ending in its add pebble. The open layout of a house of
/// few tags.
struct GharGroupSection: View {
    let store: GharStore
    let group: GharHouse.Group
    /// The pebble cell's width at the default text size.
    let cell: CGFloat
    /// The light whose inspector is docked beside the page (landscape).
    var focused: GharDevice?
    /// The zoom transition's namespace, shared with the group's page.
    var zoom: Namespace.ID?
    let menu: [[HoldItem]]
    /// Opens the group's page.
    let openGroup: () -> Void
    let openDevice: (GharDevice) -> Void
    let addLights: (GharDevice.Tag) -> Void
    /// Opens the new tag sheet with the group's devices ticked; given for the devices with no tag.
    var tagThese: (() -> Void)?

    var body: some View {
        let summary = GharHouse.summarize(group.devices)
        VStack(alignment: .leading, spacing: Spacing.x3) {
            HStack(spacing: Spacing.x3) {
                HoldCell(action: openGroup, title: group.name, hugs: true, menu: menu) {
                    SectionHeader(title: group.name, count: GharHouse.detail(summary), chevron: true) { EmptyView() }
                        .frame(minHeight: 44)
                        .contentShape(.rect)
                }
                .modifier(ZoomSource(id: group.id, zoom: zoom))
                .accessibilityHint("Opens \(group.name). Hold for its menu.")
                Spacer(minLength: 0)
                if summary.power != nil {
                    GharPowerButton(summary: summary, name: group.name) { store.switchGroup(group.devices) }
                }
            }
            if summary.dimmable {
                LevelBar(summary: summary) { store.setLevel($0, GharHouse.lights(group.devices)) }
            }
            GharPebbles(store: store, devices: group.devices, tag: group.tag, focused: focused, cell: cell, open: openDevice, addLights: addLights, tagThese: group.tag == nil ? tagThese : nil)
        }
    }
}

/// Marks a view as the source of the group page's zoom transition when a namespace is given.
struct ZoomSource: ViewModifier {
    let id: String
    let zoom: Namespace.ID?

    func body(content: Content) -> some View {
        if let zoom { content.matchedTransitionSource(id: id, in: zoom) } else { content }
    }
}
