import SwiftUI

/// One tag: a brightness slab for every light carrying it with its switch, those lights as pebbles and one glass menu for the
/// other tags among them, pushed from Ghar under its own navigation bar on the field. The bar's "…" menu renames
/// the tag, adds lights to it, or deletes it, which only takes the tag off its lights; they stay.
struct TagPage: View {
    let store: GharStore
    let tagId: String

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicType
    @State private var focused: GharDevice?
    @State private var filling = false
    @State private var renaming = false
    @State private var deleting = false
    @State private var making = false
    @State private var name = ""
    @State private var switched = 0

    var body: some View {
        let tag = store.tag(tagId)
        let devices = store.devices(tagged: tagId)
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.x5) {
                if let problem = store.problem { ProblemLabel(problem, font: .callout) }
                if !devices.isEmpty {
                    BrightnessSlab(devices: devices) { on in
                        store.setOn(on, devices)
                    } commit: { level in
                        store.setLevel(level, devices)
                    }
                }
                let split = dynamicType.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Spacing.x2)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.x2))
                split {
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.x2) {
                        Text("Lights").font(.title3.weight(.bold))
                        if !devices.isEmpty { Text("\(devices.count)").font(.subheadline).foregroundStyle(.secondary) }
                    }
                    if !dynamicType.isAccessibilitySize { Spacer(minLength: 0) }
                    alsoTagged(devices)
                }
                if devices.isEmpty {
                    ContentUnavailableView("No lights carry this tag", systemImage: "tag", description: Text("Add lights from the menu."))
                }
                GharPebbles(store: store, devices: devices, tag: tag, open: { focused = $0 }, addLights: { _ in filling = true })
            }
            .padding(.horizontal, Spacing.x5)
            .padding(.top, Spacing.x2)
            .padding(.bottom, Spacing.x7)
        }
        .fieldGround()
        .navigationTitle(tag?.name ?? "")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Rename tag", systemImage: "pencil") {
                        name = tag?.name ?? ""
                        renaming = true
                    }
                    Button("Add lights", systemImage: "plus") { filling = true }
                    Divider()
                    Button("Delete tag", systemImage: "trash", role: .destructive) { deleting = true }
                } label: {
                    Label("Tag options", systemImage: "ellipsis")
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
            DevicePicker(store: store, title: "New tag", action: "Make tag", devices: devices, naming: "Tag name, like Nightstands") { name, chosen in
                await store.addTag(name, to: chosen)
            }
            .presentationDetents([.large])
        }
        .alert("Rename tag", isPresented: $renaming) {
            TextField("Tag name", text: $name)
            Button("Cancel", role: .cancel) {}
            Button("Rename") {
                let next = name.trimmingCharacters(in: .whitespacesAndNewlines)
                guard let tag, !next.isEmpty, next != tag.name else { return }
                Task { await store.rename(tag, to: next) }
            }
        }
        .confirmationDialog("Delete \(tag?.name ?? "")?", isPresented: $deleting, titleVisibility: .visible) {
            Button("Delete tag", role: .destructive) {
                guard let tag else { return }
                Task { await store.delete(tag) }
            }
        } message: {
            Text("The tag comes off its \(devices.count == 1 ? "device" : "\(devices.count) devices"). The devices stay.")
        }
        .onChange(of: tag == nil) { _, gone in
            if gone && store.loaded { dismiss() }
        }
    }

    /// The other tags among these lights as one glass menu: choosing one switches the lights that carry it here. Nothing shows
    /// when these lights carry no other tag.
    @ViewBuilder private func alsoTagged(_ devices: [GharDevice]) -> some View {
        let others = GharLayout.tags(devices).filter { $0.id != tagId }
        Menu {
            ForEach(others) { set in
                let summary = GharLayout.summary(set.devices)
                Button {
                    switched += 1
                    store.setOn(summary.on == 0, set.devices)
                } label: {
                    Text(set.name)
                    Text("\(GharLayout.status(summary)) here")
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
