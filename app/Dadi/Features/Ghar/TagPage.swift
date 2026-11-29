import SwiftUI

/// One tag: a brightness slab for every light carrying it with its switch,
/// those lights, the other tags among them, and renaming the tag or adding
/// lights to it. The "…" menu also deletes the tag, which only takes the tag
/// off its lights; they stay.
struct TagPage: View {
    let store: GharStore
    let tagId: String

    @Environment(\.dismiss) private var dismiss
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
            VStack(alignment: .leading, spacing: 0) {
                if !devices.isEmpty {
                    TagSlab(devices: devices) { on in
                        store.setOn(on, devices)
                    } commit: { level in
                        store.setLevel(level, devices)
                    }
                    .padding(.top, Spacing.x3)
                    Text("Drag up or down to set every light in this tag at once.")
                        .font(.caption)
                        .foregroundStyle(.inkMuted)
                        .padding(.horizontal, Spacing.x1)
                        .padding(.top, Spacing.x2)
                }
                heading("Lights")
                    .padding(.top, Spacing.x5)
                if devices.isEmpty {
                    Text("No lights carry this tag.")
                        .font(.subheadline)
                        .foregroundStyle(.inkMuted)
                }
                LazyVGrid(columns: [GridItem(.flexible(), spacing: Spacing.x3), GridItem(.flexible(), spacing: Spacing.x3)], spacing: Spacing.x3) {
                    ForEach(devices) { device in
                        LightTile(device: device, height: 116)
                            .onTapGesture {
                                guard device.online, device.has("on_off") else {
                                    focused = device
                                    return
                                }
                                switched += 1
                                store.toggle(device)
                            }
                            .onLongPressGesture(minimumDuration: 0.35) {
                                switched += 1
                                focused = device
                            }
                    }
                }
                .animation(Motion.settle, value: devices.map(\.id))
                if !devices.isEmpty {
                    heading("Also tagged")
                        .padding(.top, Spacing.x6)
                    ScrollView(.horizontal) {
                        HStack(spacing: Spacing.x2) {
                            ForEach(GharLayout.tags(devices).filter { $0.id != tagId }) { set in
                                tagChip(set)
                            }
                            Button { making = true } label: {
                                Chip(title: "New tag", dashed: true, height: 38)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, Spacing.x5)
                        .padding(.vertical, 2)
                    }
                    .scrollIndicators(.hidden)
                    .padding(.horizontal, -Spacing.x5)
                }
            }
            .padding(.horizontal, Spacing.x5)
            .padding(.bottom, Spacing.x7)
        }
        .background { FieldBloom() }
        .safeAreaBar(edge: .top) { topBar(tag: tag) }
        .safeAreaBar(edge: .bottom) {
            if let tag {
                HStack(spacing: Spacing.x2) {
                    Button { name = tag.name; renaming = true } label: {
                        Text("Rename tag").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(GharButtonStyle(height: 46))
                    Button { filling = true } label: {
                        Text("Add lights").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(GharButtonStyle(prominent: true, height: 46))
                }
                .padding(.horizontal, Spacing.x5)
                .padding(.bottom, Spacing.x2)
            }
        }
        .sensoryFeedback(.press, trigger: switched)
        .sheet(item: $focused) { device in
            LightSheet(store: store, deviceId: device.id)
                .sheetSurface(cornerRadius: 34)
        }
        .sheet(isPresented: $filling) {
            if let tag {
                DevicePicker(store: store, title: "Add lights to \(tag.name)", action: "Add", devices: store.devices.filter { !$0.tags.contains(tag) }) { _, chosen in
                    await store.addTag(tag.name, to: chosen)
                }
                .sheetSurface()
            }
        }
        .sheet(isPresented: $making) {
            DevicePicker(store: store, title: "New tag", action: "Make tag", devices: devices, naming: "Tag name, like Nightstands") { name, chosen in
                await store.addTag(name, to: chosen)
            }
            .sheetSurface()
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

    private func topBar(tag: GharDevice.Tag?) -> some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "chevron.left")
                    .font(.body.weight(.semibold))
                    .frame(width: 22, height: 22)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .accessibilityLabel("Back to Ghar")
            Spacer()
            if let tag {
                NameBubble(title: tag.name)
            }
            Spacer()
            Menu {
                Button("Rename tag", systemImage: "pencil") {
                    name = tag?.name ?? ""
                    renaming = true
                }
                Button("Add lights", systemImage: "plus") { filling = true }
                Divider()
                Button("Delete tag", systemImage: "trash", role: .destructive) { deleting = true }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.body.weight(.semibold))
                    .frame(width: 22, height: 22)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .accessibilityLabel("Tag options")
        }
        .controlSize(.large)
        .padding(.horizontal, Spacing.x4)
        .padding(.top, Spacing.x1)
        .padding(.bottom, Spacing.x3)
    }

    private func heading(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.footnote.weight(.semibold))
            .tracking(1.2)
            .foregroundStyle(.inkMuted)
            .padding(.bottom, Spacing.x2)
    }

    /// Another tag among these lights: its name and how many of them carry
    /// it. Tapping it switches those lights, and its mark glows in their
    /// light while any is on.
    private func tagChip(_ set: GharTagSet) -> some View {
        let summary = GharLayout.summary(set.devices)
        return Button {
            switched += 1
            store.setOn(summary.on == 0, set.devices)
        } label: {
            HStack(spacing: Spacing.x2) {
                Image(systemName: "tag")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(summary.color.map { AnyShapeStyle($0.color) } ?? AnyShapeStyle(Color.sageDeep))
                Text("\(set.name) · \(set.devices.count)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.sageDeep)
            }
            .padding(.horizontal, Spacing.x3)
            .frame(height: 38)
            .background(Color.bone, in: .capsule)
            .overlay(Capsule().strokeBorder(Color.sageLine.opacity(0.7), lineWidth: 1))
            .animation(Motion.snap, value: summary.on)
        }
        .buttonStyle(.plain)
        .accessibilityValue(GharLayout.status(summary))
        .accessibilityHint("Switches the lights that carry this tag here")
    }
}
