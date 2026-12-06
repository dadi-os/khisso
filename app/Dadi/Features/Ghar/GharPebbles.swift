import SwiftUI

/// GharPebbles lays devices out as a grid of light pebbles: tap switches a light (one that cannot be switched or is out of
/// reach opens its sheet), hold lifts it into the system context menu with its settings, brightness steps and tags. A tag's
/// grid ends with a pebble that adds lights to it; the grid of the devices with no tag ends with one that tags them. The grid fits as many columns as the room and the text size allow.
struct GharPebbles: View {
    let store: GharStore
    let devices: [GharDevice]
    /// The tag these devices were chosen by, which the closing add pebble belongs to.
    var tag: GharDevice.Tag?
    /// The light whose inspector is docked beside the grid, if any.
    var focused: GharDevice?
    /// Opens a light's sheet or inspector.
    let open: (GharDevice) -> Void
    /// Opens the sheet that adds lights to the tag.
    let addLights: (GharDevice.Tag) -> Void
    /// Opens the new tag sheet with these devices ticked; given for the devices with no tag.
    var tagThese: (() -> Void)?

    @ScaledMetric(relativeTo: .title) private var cell: CGFloat = 100
    @State private var switched = 0
    /// A fixed column count (landscape, where a house's lights fit one row), or nil to fit as many as the width allows.
    private let fixedColumns: Int?

    /// A pebble grid whose cells are `cell` points wide at the default text size; landscape asks for larger ones.
    init(store: GharStore, devices: [GharDevice], tag: GharDevice.Tag? = nil, focused: GharDevice? = nil, cell: CGFloat = 100, columns: Int? = nil, open: @escaping (GharDevice) -> Void, addLights: @escaping (GharDevice.Tag) -> Void, tagThese: (() -> Void)? = nil) {
        self.store = store
        self.devices = devices
        self.tag = tag
        self.focused = focused
        self.open = open
        self.addLights = addLights
        self.tagThese = tagThese
        self.fixedColumns = columns
        _cell = ScaledMetric(wrappedValue: cell, relativeTo: .title)
    }

    private var gridColumns: [GridItem] {
        guard let fixedColumns else { return [GridItem(.adaptive(minimum: cell, maximum: cell * 1.5), spacing: Spacing.x2, alignment: .top)] }
        return Array(repeating: GridItem(.flexible(minimum: cell * 0.8, maximum: cell * 1.5), spacing: Spacing.x2, alignment: .top), count: fixedColumns)
    }

    var body: some View {
        LazyVGrid(columns: gridColumns, spacing: Spacing.x5) {
            ForEach(devices) { device in
                HoldCell(action: { tap(device) }, menu: menu(device)) {
                    LightPebble(device: device, size: cell * 0.9, selected: focused?.id == device.id)
                }
                .accessibilityIdentifier("light-pebble")
            }
            if let tag {
                Button { addLights(tag) } label: { closingPebble("Add", symbol: "plus") }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Add lights to \(tag.name)")
            } else if let tagThese {
                Button(action: tagThese) { closingPebble("Tag", symbol: "tag") }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Tag these devices")
            }
        }
        .dadiAnimation(Motion.settle, value: devices.map(\.id))
        .sensoryFeedback(.press, trigger: switched)
    }

    private func closingPebble(_ title: String, symbol: String) -> some View {
        VStack(spacing: Spacing.x2) {
            GlassPebble(symbol: symbol, hue: .sageDeep, ink: .sageDeep, size: cell * 0.9, strength: 0, ring: .dashed(.sageDeep))
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.sageDeep)
        }
        .frame(maxWidth: .infinity)
        .contentShape(.rect)
    }

    private func tap(_ device: GharDevice) {
        guard device.isReachable, device.has("on_off") else { return open(device) }
        switched += 1
        store.toggle(device)
    }

    /// A light's hold menu: its settings; on or off; a Brightness submenu; and its tags, each ticked where the light carries it.
    private func menu(_ device: GharDevice) -> [[HoldItem]] {
        var control: [HoldItem] = []
        if device.isReachable, device.has("on_off") {
            control.append(HoldItem(title: device.isOn == true ? "Turn off" : "Turn on", symbol: device.isOn == true ? "lightbulb.slash" : "lightbulb.fill") {
                switched += 1
                store.toggle(device)
            })
        }
        if device.isReachable, device.has("level") {
            control.append(HoldItem(title: "Brightness", symbol: "sun.max", children: [100, 75, 50, 25].map { level in
                HoldItem(title: "\(level)%") {
                    switched += 1
                    store.setLevel(level, [device])
                }
            }))
        }
        let tags = GharHouse.tagGroups(store.devices).map { candidate in
            let carried = device.tagNames.contains(candidate.name)
            return HoldItem(title: candidate.name, checked: carried) {
                let next = carried ? device.tagNames.filter { $0 != candidate.name } : device.tagNames + [candidate.name]
                Task { await store.setTags(next, on: device) }
            }
        }
        return [
            [HoldItem(title: "Light settings", symbol: "slider.horizontal.3") { open(device) }],
            control,
            tags.isEmpty ? [] : [HoldItem(title: "Tags", symbol: "tag", children: tags)],
        ]
    }
}
