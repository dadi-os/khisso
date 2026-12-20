import SwiftUI

/// One group of the house, pushed from Ghar under its own navigation bar on the field: a tag, or the devices that carry no
/// tag. A brightness slab for its lights with their switch, its devices as pebbles and one glass menu for the other tags among
/// them. The bar's "…" menu renames a tag, adds lights to it, or deletes it, which only takes the tag off its devices (they
/// stay); for the untagged devices it tags them.
struct TagPage: View {
    let store: GharStore
    /// A tag's id, or `GharHouse.untaggedID`.
    let groupId: String

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicType
    @State private var focused: GharDevice?
    @State private var filling = false
    @State private var renaming: GharDevice.Tag?
    @State private var deleting: GharDevice.Tag?
    @State private var making = false
    @State private var switched = 0

    var body: some View {
        let tag = store.tag(groupId)
        let untagged = groupId == GharHouse.untaggedID
        let devices = store.devices(in: groupId)
        let lights = GharHouse.lights(devices)
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.x5) {
                if let problem = store.problem { ProblemLabel(problem, font: .callout) }
                if !lights.isEmpty {
                    BrightnessSlab(devices: lights) { on in
                        store.setOn(on, lights)
                    } commit: { level in
                        store.setLevel(level, lights)
                    }
                }
                let split = dynamicType.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.x2)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.x2))
                split {
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.x2) {
                        Text(devices.allSatisfy(\.isLight) ? "Lights" : "Devices").font(.title3.weight(.bold))
                        if !devices.isEmpty { Text("\(devices.count)").contentTransition(.numericText()).font(.subheadline).foregroundStyle(.secondary) }
                    }
                    if !dynamicType.isAccessibilitySize { Spacer(minLength: 0) }
                    if untagged {
                        Button("Tag these", systemImage: "tag") { making = true }
                            .buttonStyle(.glass)
                            .buttonBorderShape(.capsule)
                            .controlSize(.small)
                    } else {
                        alsoTagged(devices)
                    }
                }
                if devices.isEmpty {
                    ContentUnavailableView("No lights carry this tag", systemImage: "tag", description: Text("Add lights from the menu."))
                }
                GharPebbles(store: store, devices: devices, tag: tag, open: { focused = $0 }, addLights: { _ in filling = true }, tagThese: untagged ? { making = true } : nil)
            }
            .padding(.horizontal, Spacing.x5)
            .padding(.top, Spacing.x2)
            .padding(.bottom, Spacing.x7)
        }
        .fieldGround()
        .navigationTitle(untagged ? GharHouse.untaggedName : tag?.name ?? "")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    if let tag {
                        Button("Rename tag", systemImage: "pencil") { renaming = tag }
                        Button("Add lights", systemImage: "plus") { filling = true }
                        Divider()
                        Button("Delete tag", systemImage: "trash", role: .destructive) { deleting = tag }
                    } else {
                        Button("Tag these", systemImage: "tag") { making = true }
                    }
                } label: {
                    Label(untagged ? "Untagged options" : "Tag options", systemImage: "ellipsis")
                }
            }
        }
        .sensoryFeedback(.press, trigger: switched)
        .sheet(item: $focused) { device in
            LightSheet(store: store, deviceId: device.id)
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $filling) {
            if let tag {
                DevicePicker(store: store, title: "Add lights to \(tag.name)", action: "Add", devices: store.devices.filter { !$0.tags.contains(tag) }) { _, chosen in
                    await store.addTag(tag.name, to: chosen)
                }
                .presentationDetents([.large])
            }
        }
        .sheet(isPresented: $making) {
            DevicePicker(store: store, title: "New tag", action: "Make tag", devices: devices, naming: "Tag name, like Nightstands", preselected: untagged ? Set(devices.map(\.id)) : []) { name, chosen in
                await store.addTag(name, to: chosen)
            }
            .presentationDetents([.large])
        }
        .gharTagEditing(store, renaming: $renaming, deleting: $deleting)
        .onChange(of: untagged ? devices.isEmpty : tag == nil) { _, gone in
            if gone && store.loaded { dismiss() }
        }
    }

    /// The other tags among these lights as one glass menu: choosing one switches the lights that carry it here. Nothing shows
    /// when these lights carry no other tag.
    @ViewBuilder private func alsoTagged(_ devices: [GharDevice]) -> some View {
        let others = GharHouse.tagGroups(devices).filter { $0.id != groupId }
        Menu {
            ForEach(others) { set in
                Button {
                    switched += 1
                    store.switchGroup(set.devices)
                } label: {
                    Text(set.name)
                    Text("\(GharHouse.line(GharHouse.summarize(set.devices))) here")
                }
            }
            if !others.isEmpty { Divider() }
            Button("New tag", systemImage: "plus") { making = true }
        } label: {
            Label("Also tagged", systemImage: "tag")
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.capsule)
        .controlSize(.small)
    }
}
