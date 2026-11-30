import SwiftUI

/// GharPebbles lays devices out as a grid of light pebbles: tap switches a light (one that cannot be switched or is out of
/// reach opens its sheet), hold lifts it into the system context menu with its settings, brightness steps and tags. A tag's
/// grid ends with a pebble that adds lights to it. The grid fits as many columns as the room and the text size allow.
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

    @ScaledMetric(relativeTo: .title) private var cell: CGFloat = 100
    @State private var switched = 0
    /// A fixed column count (landscape, where a house's lights fit one row), or nil to fit as many as the width allows.
    private let fixedColumns: Int?

    /// A pebble grid whose cells are `cell` points wide at the default text size; landscape asks for larger ones.
    init(store: GharStore, devices: [GharDevice], tag: GharDevice.Tag? = nil, focused: GharDevice? = nil, cell: CGFloat = 100, columns: Int? = nil, open: @escaping (GharDevice) -> Void, addLights: @escaping (GharDevice.Tag) -> Void) {
        self.store = store
        self.devices = devices
        self.tag = tag
        self.focused = focused
        self.open = open
        self.addLights = addLights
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
                Button { tap(device) } label: {
                    LightPebble(device: device, size: cell * 0.9, selected: focused?.id == device.id)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("light-pebble")
                .contextMenu { menu(device) } preview: {
                    LightPebble(device: device, size: 120).padding(Spacing.x6)
                }
                
            }
            if let tag {
                Button { addLights(tag) } label: { addPebble }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Add lights to \(tag.name)")
            }
        }
        .dadiAnimation(Motion.settle, value: devices.map(\.id))
        .sensoryFeedback(.press, trigger: switched)
    }

    private var addPebble: some View {
        VStack(spacing: Spacing.x2) {
            GlassPebble(symbol: "plus", hue: .sageDeep, ink: .sageDeep, size: cell * 0.9, strength: 0, ring: .dashed(.sageDeep))
            Text("Add").font(.subheadline.weight(.semibold)).foregroundStyle(.sageDeep)
        }
        .frame(maxWidth: .infinity)
        .contentShape(.rect)
    }

    private func tap(_ device: GharDevice) {
        guard device.online, device.has("on_off") else { return open(device) }
        switched += 1
        store.toggle(device)
    }

    @ViewBuilder private func menu(_ device: GharDevice) -> some View {
        Button("Light settings", systemImage: "slider.horizontal.3") { open(device) }
        if device.online, device.has("on_off") {
            Button(device.isOn == true ? "Turn off" : "Turn on", systemImage: device.isOn == true ? "lightbulb.slash" : "lightbulb.fill") {
                switched += 1
                store.toggle(device)
            }
        }
        if device.online, device.has("level") {
            Menu("Brightness", systemImage: "sun.max") {
                ForEach([100, 75, 50, 25], id: \.self) { level in
                    Button("\(level)%") {
                        switched += 1
                        store.setLevel(level, [device])
                    }
                }
            }
        }
        Menu("Tags", systemImage: "tag") {
            ForEach(GharLayout.tags(store.devices)) { candidate in
                Toggle(candidate.name, isOn: Binding(get: { device.tagNames.contains(candidate.name) }, set: { joined in
                    let next = joined ? device.tagNames + [candidate.name] : device.tagNames.filter { $0 != candidate.name }
                    Task { await store.setTags(next, on: device) }
                }))
            }
        }
    }
}
