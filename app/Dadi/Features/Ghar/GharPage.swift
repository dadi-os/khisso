import SwiftUI

/// Ghar: the house by its tags, under the pinned title: every tag, widest first, with its partial state, its power button and
/// its devices as cards around their pebbles, and the devices with no tag last. A house of few tags lays every group open with
/// pebbles as large as the page allows (GharHouse.layout); a house of many is a list of compact cards that open onto the tag's
/// page, pushed as any page is. Tap a pebble to switch it; hold a device or a group for its menu. All off sits in the bar while
/// a light is on. The page reads Ghar again whenever Ghar announces a change, so changes made elsewhere show up at once.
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
    @Environment(\.landscape) private var landscape
    @Environment(\.gharRehearsal) private var rehearsal
    @State private var rehearsed = false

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
        }
        .pinnedLeadingTitle("Ghar")
        .toolbar {
            if !GharHouse.lit(store.devices).isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        switched += 1
                        store.allOff()
                    } label: {
                        Text("All off").padding(.horizontal, Spacing.x1).frame(minHeight: 44)
                    }
                }
                ToolbarSpacer(.fixed, placement: .topBarTrailing)
            }
            if store.loaded, !store.devices.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("New tag", systemImage: "plus") { making = NewTag() }
                }
            }
        }
        .sensoryFeedback(.press, trigger: switched)
        .task(id: store.changes) { await store.load() }
        .task(id: rehearsal) { await rehearse() }
    }

    /// Plays the harness's rehearsal: opens the group or the light it names once the page has settled, then goes back.
    private func rehearse() async {
        guard let rehearsal, !rehearsed else { return }
        rehearsed = true
        try? await Task.sleep(for: .seconds(GharRehearsal.opensAfter))
        if let device = store.devices.first(where: { "light \($0.id)" == rehearsal }) { focused = device } else { opened = rehearsal }
        // Not this task: the page leaves the screen once the group's page covers it, which would cancel the wait.
        Task { @MainActor [$focused, $opened] in
            try? await Task.sleep(for: .seconds(GharRehearsal.closesAfter))
            ($focused.wrappedValue, $opened.wrappedValue) = (nil, nil)
        }
    }

    private var portrait: some View {
        let groups = GharHouse.groups(store.devices)
        let layout = GharHouse.layout(groups, width: room.width - 2 * Spacing.x5, height: room.height - GharHouse.Measure.top, scale: scale)
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: Spacing.x2) {
                    if let error = store.error, !store.devices.isEmpty { ProblemLabel(error, font: .callout) }
                    if let problem = store.problem { ProblemLabel(problem, font: .callout) }
                }
                .padding(.bottom, store.error != nil || store.problem != nil ? Spacing.x3 : 0)
                .reveals(on: "\(store.error ?? "")\(store.problem ?? "")")
                switch layout {
                case .open(let pebble):
                    VStack(alignment: .leading, spacing: GharHouse.Measure.gap) {
                        ForEach(groups) { group in
                            GharGroupSection(store: store, group: group, pebble: pebble, menu: menu(group), openGroup: { opened = group.id }, openDevice: { focused = $0 }, addLights: { filling = $0 }) { making = NewTag(preselected: Set(group.devices.map(\.id))) }
                                .transition(.opacity)
                        }
                    }
                    .transition(.opacity)
                case .list:
                    VStack(spacing: Spacing.x2) {
                        ForEach(groups) { group in
                            GharGroupRow(store: store, group: group, menu: menu(group)) { opened = group.id }
                                .transition(.opacity)
                        }
                    }
                    .transition(.opacity)
                }
                GharPhase(store: store, columns: 3)
            }
            .dadiAnimation(Motion.reflow, value: GharPage.shape(groups, layout))
            .padding(.horizontal, Spacing.x5)
            .padding(.top, GharHouse.Measure.top)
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

    /// What moves the page's groups: which groups there are, how many devices each holds, and the layout. A change reflows them
    /// on Motion.reflow (cards glide, rows fade in and out); a light switching does not.
    private static func shape(_ groups: [GharHouse.Group], _ layout: GharHouse.Layout) -> String {
        "\(groups.map { "\($0.id):\($0.devices.count)" })\(layout)"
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

/// GharRehearsal is when the harness's open scenes open a group or a light on the Ghar page and go back (`gharRehearsal`):
/// the harness cannot touch the screen, so the page plays the opening that a screen recording of the simulator films.
enum GharRehearsal {
    static let opensAfter: Double = 6.5
    static let closesAfter: Double = 4
}

extension EnvironmentValues {
    /// A group id, or "light <device id>", the Ghar page opens and closes on its own, for the harness's opening frames; nil in the app.
    @Entry var gharRehearsal: String?
}
