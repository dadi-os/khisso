import SwiftUI

/// Ghar in landscape, a switchboard: what is on with the two scenes (All off and Evening) across the top, the tags as chips
/// with how many of their lights are on, the chosen group's name, switch and brightness on one line, and the devices as a grid
/// of tiles (tap switches, hold opens the light). The light's inspector docks on the trailing edge in place of the sheet and the
/// grid gives it room instead of hiding behind it.
struct GharLandscape: View {
    let store: GharStore
    /// What the chips narrow the devices to, shared with the drawer.
    @Binding var filter: GharPage.Filter
    /// The light whose inspector is docked; nil leaves the grid the full width.
    @Binding var focused: GharDevice?
    /// Opens a tag's page.
    let openTag: (GharDevice.Tag) -> Void
    /// Opens the new tag sheet.
    let newTag: () -> Void
    /// Opens the sheet that adds lights to a tag.
    let addLights: (GharDevice.Tag) -> Void

    @State private var switched = 0

    var body: some View {
        let tags = GharLayout.tags(store.devices)
        HStack(spacing: 0) {
            devices(tags: tags)
            if let focused, store.device(focused.id) != nil {
                Rectangle().fill(.rule).frame(width: 1)
                inspector(focused)
            }
        }
        .sensoryFeedback(.press, trigger: switched)
        .animation(Motion.settle, value: focused?.id)
        .denseDynamicType()
    }

    private func devices(tags: [GharTagSet]) -> some View {
        let set: GharTagSet? = if case .tag(let id) = filter { tags.first { $0.id == id } } else { nil }
        let shown = set?.devices ?? store.devices
        let summary = GharLayout.summary(shown)
        return ScrollView {
            VStack(alignment: .leading, spacing: Spacing.x3) {
                if focused == nil {
                    HStack(spacing: Spacing.x3) {
                        headline
                        chips(tags)
                        scenes
                    }
                } else {
                    VStack(alignment: .leading, spacing: Spacing.x2) {
                        HStack(spacing: Spacing.x3) {
                            headline
                            Spacer(minLength: Spacing.x2)
                            scenes
                        }
                        chips(tags)
                    }
                }
                HStack(spacing: Spacing.x3) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(set?.name ?? "Everywhere").font(.headline).foregroundStyle(.ink)
                        Text(GharLayout.status(summary)).font(.footnote).foregroundStyle(.inkMuted).contentTransition(.numericText())
                    }
                    if shown.contains(where: { $0.has("level") }) {
                        LevelBar(summary: summary) { store.setLevel($0, shown) }
                            .frame(maxWidth: 360)
                    }
                    Spacer(minLength: 0)
                    if let tag = set?.tag {
                        Button("Open tag") { openTag(tag) }.buttonStyle(GharButtonStyle(height: 36))
                    }
                    if summary.total > 0 {
                        Toggle("Switch \(set?.name ?? "Everywhere")", isOn: Binding { summary.on > 0 } set: { store.setOn($0, shown) }).labelsHidden()
                    }
                }
                if let error = store.error { ProblemLabel(error, font: .callout) }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Spacing.x3), count: focused == nil ? 4 : 3), spacing: Spacing.x3) {
                    ForEach(shown) { tile($0) }
                    if let tag = set?.tag {
                        Button { addLights(tag) } label: { addTile }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Add a device to \(tag.name)")
                    }
                }
                .animation(Motion.settle, value: shown.map(\.id))
                PhasePlaceholder(phase: store.phase, rows: 2, rowHeight: 96, emptyTitle: "No devices yet", emptyDetail: "Add devices from the Ghar page on your Mac or the box.")
            }
            .padding(.horizontal, Spacing.x4)
            .padding(.top, Spacing.x1)
            .padding(.bottom, Spacing.x4)
        }
        .scrollIndicators(.hidden)
        .refreshable { await store.load() }
    }

    private var headline: some View {
        Text(GharLayout.headline(GharLayout.summary(store.devices)))
            .font(.title3.weight(.bold))
            .foregroundStyle(.ink)
            .lineLimit(1)
            .fixedSize()
            .contentTransition(.numericText())
    }

    private var scenes: some View {
        HStack(spacing: Spacing.x2) {
            Button("All off") {
                switched += 1
                store.setOn(false, store.devices)
            }
            Button {
                switched += 1
                store.evening()
            } label: {
                Label("Evening", systemImage: "moon")
            }
        }
        .buttonStyle(GharButtonStyle(height: 36))
        .fixedSize()
    }

    private func chips(_ tags: [GharTagSet]) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: Spacing.x2) {
                chip("Everywhere", symbol: nil, count: GharLayout.summary(store.devices), target: .everywhere)
                ForEach(tags) { set in
                    chip(set.name, symbol: "tag", count: GharLayout.summary(set.devices), target: .tag(set.id))
                        .contentShape(.contextMenuPreview, .rect(cornerRadius: 17, style: .continuous))
                        .contextMenu {
                            Button("Open tag", systemImage: "arrow.up.left.and.arrow.down.right") { openTag(set.tag) }
                            Button("Turn on", systemImage: "lightbulb.fill") { switched += 1; store.setOn(true, set.devices) }
                            Button("Turn off", systemImage: "lightbulb") { switched += 1; store.setOn(false, set.devices) }
                        }
                }
                Button(action: newTag) { Chip(title: "New tag", symbol: "plus", dashed: true) }.buttonStyle(.plain)
            }
        }
        .scrollIndicators(.hidden)
    }

    private func chip(_ title: String, symbol: String?, count: GharSummary, target: GharPage.Filter) -> some View {
        let selected = filter == target
        return Button {
            withAnimation(Motion.snap) { filter = target }
        } label: {
            Chip(title: count.total == 0 ? title : "\(title)  \(count.on)/\(count.total)", symbol: symbol, selected: selected)
                .background { if selected { Capsule().fill(Color.sageDeep) } }
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.pick, trigger: selected)
    }

    private func tile(_ device: GharDevice) -> some View {
        LightTile(device: device, height: 96)
            .overlay { if focused?.id == device.id { RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(Color.sageDeep, lineWidth: 2) } }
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
            Text("Add a device").font(.subheadline.weight(.semibold))
        }
        .foregroundStyle(.sageDeep)
        .frame(maxWidth: .infinity, minHeight: 96)
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(Color.sageLine, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
        .contentShape(.rect(cornerRadius: 26))
    }

    private func inspector(_ device: GharDevice) -> some View {
        LightSheet(store: store, deviceId: device.id)
            .id(device.id)
            .frame(width: 330)
            .overlay(alignment: .topTrailing) {
                Button { focused = nil } label: {
                    Image(systemName: "xmark").font(.footnote.weight(.bold)).foregroundStyle(.inkMuted).frame(width: 36, height: 36).contentShape(.circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close the light")
            }
            .transition(.move(edge: .trailing).combined(with: .opacity))
    }
}
