import SwiftUI

/// GharPebbles lays devices out as cards around their light pebbles, spaced and held as the pinned agents' tiles are (the same
/// PresenceGridLayout, insets and HoldCell card): tap switches a light (one that cannot be switched or is out of reach opens
/// its sheet), hold lifts the card with its settings, brightness steps and tags. A tag's grid ends with a card that adds lights
/// to it; the grid of the devices with no tag ends with one that tags them. As many cards sit across as the width and the text
/// size allow, and cards glide to their places as devices come and go.
struct GharPebbles: View {
    let store: GharStore
    let devices: [GharDevice]
    /// The tag these devices were chosen by, which the closing add card belongs to.
    var tag: GharDevice.Tag?
    /// The light whose inspector is docked beside the grid, if any.
    var focused: GharDevice?
    /// Opens a light's sheet or inspector.
    let open: (GharDevice) -> Void
    /// Opens the sheet that adds lights to the tag.
    let addLights: (GharDevice.Tag) -> Void
    /// Opens the new tag sheet with these devices ticked; given for the devices with no tag.
    var tagThese: (() -> Void)?

    @ScaledMetric(relativeTo: .title) private var pebble: CGFloat = GharHouse.pagePebble
    @State private var width: CGFloat = 0
    @State private var switched = 0

    /// A grid whose pebbles are `pebble` points across at the default text size.
    init(store: GharStore, devices: [GharDevice], tag: GharDevice.Tag? = nil, focused: GharDevice? = nil, pebble: CGFloat = GharHouse.pagePebble, open: @escaping (GharDevice) -> Void, addLights: @escaping (GharDevice.Tag) -> Void, tagThese: (() -> Void)? = nil) {
        self.store = store
        self.devices = devices
        self.tag = tag
        self.focused = focused
        self.open = open
        self.addLights = addLights
        self.tagThese = tagThese
        _pebble = ScaledMetric(wrappedValue: pebble, relativeTo: .title)
    }

    var body: some View {
        let card = GharHouse.Measure.card(pebble)
        let room = width > 0 ? width : 360
        let columns = max(1, Int((room + GharHouse.Measure.cardGap) / (card + GharHouse.Measure.cardGap)))
        PresenceGridLayout(columns: columns) {
            ForEach(devices) { device in
                HoldCell(action: { tap(device) }, title: device.name, menu: menu(device)) {
                    LightPebble(device: device, size: pebble, selected: focused?.id == device.id)
                        .padding(PresenceGridLayout.cellInsets)
                }
                .accessibilityIdentifier("light-pebble")
                .transition(.opacity)
            }
            if let tag {
                Button { addLights(tag) } label: { closing("Add", symbol: "plus") }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Add lights to \(tag.name)")
            } else if let tagThese {
                Button(action: tagThese) { closing("Tag", symbol: "tag") }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Tag these devices")
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .dadiAnimation(Motion.reflow, value: "\(devices.map(\.id))\(columns)")
        .sensoryFeedback(.press, trigger: switched)
    }

    /// The card that closes a grid: a dashed glass pebble that adds lights to the tag or tags the untagged devices.
    private func closing(_ title: String, symbol: String) -> some View {
        VStack(spacing: Spacing.x2) {
            GlassPebble(symbol: symbol, hue: .sageDeep, ink: .sageDeep, size: pebble, strength: 0, ring: .dashed(.sageDeep))
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.sageDeep)
        }
        .frame(maxWidth: .infinity)
        .padding(PresenceGridLayout.cellInsets)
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
            control.append(HoldItem(title: device.isLit ? "Turn off" : "Turn on", symbol: device.isLit ? "lightbulb.slash" : "lightbulb.fill") {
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
