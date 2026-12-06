import SwiftUI

/// Ghar: the house by its tags. Under the pinned title one line says what is on and where; then every tag, widest first, with
/// its partial state, its power button and its devices as pebbles, and the devices with no tag last. A house of few tags lays
/// every group open with pebbles as large as the page allows (GharHouse.layout); a house of many is a list of compact rows that
/// open onto the tag's page. Tap a pebble to switch it, hold it or a tag for its menu. All off sits in the bar while a light is
/// on. The page reads Ghar again whenever Ghar announces a change, so changes made elsewhere show up at once.
struct GharPage: View {
    let store: GharStore

    @State private var focused: GharDevice?
    /// The group whose page is pushed: a tag's id or GharHouse.untaggedID.
    @State private var opened: String?
    @State private var filling: GharDevice.Tag?
    @State private var making: NewTag?
    @State private var renaming: GharDevice.Tag?
    @State private var deleting: GharDevice.Tag?
    /// The scroll's visible size between the bar and the dock (its container, already inside the insets), which picks the layout.
    @State private var room: CGSize = .zero
    @State private var switched = 0
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1
    @Namespace private var zoom
    @Environment(\.landscape) private var landscape

    /// The new tag sheet, holding the devices ticked when it opens.
    private struct NewTag: Identifiable {
        let id = UUID()
        var preselected: Set<String> = []
    }

    var body: some View {
        Group {
            if landscape {
                GharLandscape(store: store, focused: $focused, menu: menu(_:), openGroup: { opened = $0 }, addLights: { filling = $0 }) { making = NewTag(preselected: $0) }
            } else {
                portrait
            }
        }
        .sheet(item: Binding(get: { landscape ? nil : focused }, set: { focused = $0 })) { device in
            LightSheet(store: store, deviceId: device.id)
                .presentationDetents([.medium, .large])
        }
        .sheet(item: $filling) { tag in
            DevicePicker(store: store, title: "Add lights to \(tag.name)", action: "Add", devices: store.devices.filter { !$0.tags.contains(tag) }) { _, chosen in
                await store.addTag(tag.name, to: chosen)
            }
            .presentationDetents([.large])
        }
        .sheet(item: $making) { making in
            DevicePicker(store: store, title: "New tag", action: "Make tag", devices: store.devices, naming: "Tag name, like Ankur's bed lights", preselected: making.preselected) { name, chosen in
                await store.addTag(name, to: chosen)
            }
            .presentationDetents([.large])
        }
        .gharTagEditing(store, renaming: $renaming, deleting: $deleting)
        .navigationDestination(item: $opened) { id in
            TagPage(store: store, groupId: id)
                .navigationTransition(.zoom(sourceID: id, in: zoom))
        }
        .pinnedLeadingTitle("Ghar")
        .toolbar {
            if !GharHouse.lit(store.devices).isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("All off") {
                        switched += 1
                        store.allOff()
                    }
                }
            }
            if store.loaded, !store.devices.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("New tag", systemImage: "plus") { making = NewTag() }
                }
            }
        }
        .sensoryFeedback(.press, trigger: switched)
        .task(id: store.changes) { await store.load() }
    }

    private var portrait: some View {
        let groups = GharHouse.groups(store.devices)
        let layout = GharHouse.layout(groups, width: room.width - 2 * Spacing.x5, height: room.height - Spacing.x2, scale: scale)
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if store.loaded, !store.devices.isEmpty {
                    Text(GharHouse.houseLine(store.devices))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .contentTransition(.numericText())
                        .frame(minHeight: GharHouse.Measure.top * scale, alignment: .topLeading)
                }
                VStack(alignment: .leading, spacing: Spacing.x2) {
                    if let error = store.error, !store.devices.isEmpty { ProblemLabel(error, font: .callout) }
                    if let problem = store.problem { ProblemLabel(problem, font: .callout) }
                }
                switch layout {
                case .open(let pebble):
                    VStack(alignment: .leading, spacing: GharHouse.Measure.gap) {
                        ForEach(groups) { group in
                            GharGroupSection(store: store, group: group, cell: GharHouse.Measure.cell(pebble), zoom: zoom, menu: menu(group), openGroup: { opened = group.id }, openDevice: { focused = $0 }, addLights: { filling = $0 }) { making = NewTag(preselected: Set(group.devices.map(\.id))) }
                        }
                    }
                case .list:
                    VStack(spacing: Spacing.x2) {
                        ForEach(groups) { group in
                            GharGroupRow(store: store, group: group, zoom: zoom, menu: menu(group)) { opened = group.id }
                        }
                    }
                }
                GharPhase(store: store, columns: 3)
            }
            .dadiAnimation(Motion.settle, value: layout)
            .padding(.horizontal, Spacing.x5)
            .padding(.top, Spacing.x2)
            .padding(.bottom, Self.bottom)
            .frame(maxWidth: 820)
            .frame(maxWidth: .infinity)
        }
        .onScrollGeometryChange(for: CGSize.self) { geometry in
            CGSize(width: min(820, geometry.containerSize.width), height: geometry.containerSize.height)
        } action: { _, size in
            room = size
        }
        .refreshable { await store.load() }
    }

    /// The room left under the last group for the dock's accessory.
    private static let bottom: CGFloat = 88

    /// A group's hold menu. A tag: switch it, rename it, add lights to it, delete it. The devices with no tag: switch them, tag them.
    private func menu(_ group: GharHouse.Group) -> [[HoldItem]] {
        let on = GharHouse.switching(group.devices)
        let power: [HoldItem] = GharHouse.lights(group.devices).contains(where: \.isReachable)
            ? [HoldItem(title: on ? "Turn on" : "Turn off", symbol: on ? "lightbulb.fill" : "lightbulb.slash") {
                switched += 1
                store.switchGroup(group.devices)
            }]
            : []
        guard let tag = group.tag else {
            return [power, [HoldItem(title: "Tag these", symbol: "tag") { making = NewTag(preselected: Set(group.devices.map(\.id))) }]]
        }
        return [
            power,
            [
                HoldItem(title: "Rename", symbol: "pencil") { renaming = tag },
                HoldItem(title: "Add lights", symbol: "plus") { filling = tag },
            ],
            [HoldItem(title: "Delete tag", symbol: "trash", destructive: true) { deleting = tag }],
        ]
    }
}
