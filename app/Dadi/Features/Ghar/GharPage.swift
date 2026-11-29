import SwiftUI

/// Ghar: what is on at a glance, All off and Evening, chips to narrow to a tag
/// (the bar's menu narrows it too), then the chosen tag on the field with its
/// switch, its brightness and its lights as tiles. A device carries any number
/// of tags and shows under each. Tap a tile to switch it, hold it for the
/// light sheet, tap a tag's name for the tag page. The page reads Ghar again
/// whenever Ghar announces a change, so changes made elsewhere show up at
/// once.
struct GharPage: View {
    /// What the chips narrow the page to. A tag is held by its id, which
    /// survives a rename.
    enum Filter: Hashable {
        case everywhere
        case tag(String)
    }

    let store: GharStore
    /// What the page is narrowed to, shared with the bar's menu.
    @Binding var filter: Filter

    @State private var focused: GharDevice?
    @State private var opened: GharDevice.Tag?
    @State private var filling: GharDevice.Tag?
    @State private var naming = false
    @State private var switched = 0
    @Namespace private var zoom
    @Namespace private var chip
    @Environment(\.landscape) private var landscape

    var body: some View {
        Group {
            if landscape {
                GharLandscape(store: store, filter: $filter, focused: $focused, openTag: { opened = $0 }, newTag: { naming = true }, addLights: { filling = $0 })
            } else {
                portrait
            }
        }
        .sensoryFeedback(.press, trigger: switched)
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
        .sheet(isPresented: $naming) {
            DevicePicker(store: store, title: "New tag", action: "Make tag", devices: store.devices, naming: "Tag name, like Ankur's bed lights") { name, chosen in
                await store.addTag(name, to: chosen)
            }
            .presentationDetents([.large])
        }
        .navigationDestination(item: $opened) { tag in
            TagPage(store: store, tagId: tag.id)
                .navigationTransition(.zoom(sourceID: tag.id, in: zoom))
        }
        .navigationTitle("Ghar")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { GharMenu(store: store, filter: $filter) }
        }
        .onChange(of: store.devices) {
            switch filter {
            case .tag(let id): if store.tag(id) == nil { filter = .everywhere }
            case .everywhere: break
            }
        }
        .task(id: store.changes) { await store.load() }
    }

    /// The page in portrait: the heading, the scenes, the chips and the chosen tag's tiles in one scroll.
    private var portrait: some View {
        let tags = GharLayout.tags(store.devices)
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: Spacing.x1) {
                    Text(GharLayout.headline(GharLayout.summary(store.devices)))
                        .font(.title.weight(.bold))
                        .tracking(-0.5)
                        .foregroundStyle(.ink)
                        .contentTransition(.numericText())
                    Text(GharLayout.whereabouts(store.devices))
                        .font(.subheadline)
                        .foregroundStyle(.inkMuted)
                }
                .padding(.top, Spacing.x4)
                .padding(.bottom, Spacing.x1)
                .animation(Motion.snap, value: store.devices)

                HStack(spacing: Spacing.x2) {
                    Button("All off") {
                        switched += 1
                        store.setOn(false, store.devices)
                    }
                    Button {
                        switched += 1
                        store.evening()
                    } label: {
                        Label {
                            Text("Evening")
                        } icon: {
                            Image(systemName: "moon").foregroundStyle(Color(red: 0.722, green: 0.420, blue: 0.180))
                        }
                    }
                }
                .buttonStyle(GharButtonStyle())
                .padding(.top, Spacing.x3)
                .padding(.bottom, Spacing.x1)

                chips(tags: tags)
                    .padding(.top, Spacing.x4)

                if let error = store.error {
                    notice(error)
                }

                switch filter {
                case .tag(let id):
                    if let set = tags.first(where: { $0.id == id }) {
                        field(title: set.name, devices: set.devices, tag: set.tag)
                    }
                case .everywhere:
                    field(title: "Everywhere", devices: store.devices, tag: nil)
                }

                PhasePlaceholder(phase: store.phase, rows: 4, rowHeight: 132, emptyTitle: "No devices yet", emptyDetail: "Add devices from the Ghar page on your Mac or the box.")
            }
            .padding(.horizontal, Spacing.x5)
            .padding(.bottom, 40)
            .frame(maxWidth: 820)
            .frame(maxWidth: .infinity)
        }
        .refreshable { await store.load() }
    }

    private func chips(tags: [GharTagSet]) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: Spacing.x2) {
                chipButton(.everywhere, title: "Everywhere")
                ForEach(tags) { set in
                    chipButton(.tag(set.id), title: set.name, symbol: "tag")
                        .contentShape(.contextMenuPreview, .rect(cornerRadius: Radius.chip, style: .continuous))
                        .contextMenu {
                            Button("Open tag", systemImage: "arrow.up.left.and.arrow.down.right") { opened = set.tag }
                            Button("Turn on", systemImage: "lightbulb.fill") { switched += 1; store.setOn(true, set.devices) }
                            Button("Turn off", systemImage: "lightbulb") { switched += 1; store.setOn(false, set.devices) }
                        }
                }
                Button {
                    naming = true
                } label: {
                    Chip(title: "New tag", symbol: "plus", dashed: true)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, Spacing.x5)
            .padding(.vertical, 2)
        }
        .scrollIndicators(.hidden)
        .padding(.horizontal, -Spacing.x5)
    }

    private func chipButton(_ target: Filter, title: String, symbol: String? = nil) -> some View {
        let selected = filter == target
        return Button {
            withAnimation(Motion.snap) { filter = target }
        } label: {
            Chip(title: title, symbol: symbol, selected: selected)
                .background {
                    if selected { Capsule().fill(Color.sageDeep).matchedGeometryEffect(id: "chip", in: chip) }
                }
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.pick, trigger: selected)
    }

    /// What the chips chose, on the field: its name (a tag's opens the tag
    /// page), what is on, its switch, its brightness and its tiles. A tag ends
    /// with a tile that adds lights to it.
    private func field(title: String, devices: [GharDevice], tag: GharDevice.Tag?) -> some View {
        let summary = GharLayout.summary(devices)
        return VStack(alignment: .leading, spacing: 0) {
            HStack {
                if let tag {
                    Button { opened = tag } label: { heading(title, status: summary, chevron: true) }
                        .buttonStyle(.plain)
                        .matchedTransitionSource(id: tag.id, in: zoom)
                        .accessibilityHint("Opens the tag")
                } else {
                    heading(title, status: summary, chevron: false)
                }
                Spacer()
                if summary.total > 0 {
                    GharSwitch(isOn: summary.on > 0, label: "Switch \(title)") {
                        store.setOn(summary.on == 0, devices)
                    }
                }
            }
            .padding(.top, Spacing.x6)
            .padding(.bottom, Spacing.x2)
            if devices.contains(where: { $0.has("level") }) {
                LevelBar(summary: summary) { store.setLevel($0, devices) }
                    .padding(.bottom, Spacing.x3)
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: Spacing.x3), GridItem(.flexible(), spacing: Spacing.x3)], spacing: Spacing.x3) {
                ForEach(devices) { tile($0) }
                if let tag {
                    Button { filling = tag } label: { addTile }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Add a device to \(tag.name)")
                }
            }
            .animation(Motion.settle, value: devices.map(\.id))
        }
    }

    private func heading(_ title: String, status summary: GharSummary, chevron: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: Spacing.x1) {
                Text(title)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(.ink)
                if chevron {
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.inkFaint)
                }
            }
            Text(GharLayout.status(summary))
                .font(.footnote)
                .foregroundStyle(.inkMuted)
                .contentTransition(.numericText())
        }
        .contentShape(.rect)
    }

    private func tile(_ device: GharDevice) -> some View {
        LightTile(device: device)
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
            .transition(.scale(scale: 0.92).combined(with: .opacity))
    }

    private var addTile: some View {
        VStack(spacing: Spacing.x1) {
            Image(systemName: "plus").font(.body.weight(.semibold))
            Text("Add a device here").font(.subheadline.weight(.semibold))
        }
        .foregroundStyle(.sageDeep)
        .frame(maxWidth: .infinity, minHeight: 124)
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(Color.sageLine, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
        .contentShape(.rect(cornerRadius: 26))
    }

    private func notice(_ text: String) -> some View {
        ProblemLabel(text, font: .callout)
            .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, Spacing.x4)
        .transition(.opacity)
    }
}
