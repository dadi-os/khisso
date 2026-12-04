import SwiftUI

/// Ghar: what he does here is switch a light, turn everything off, set the evening, or set a brightness. The scenes are two
/// glass buttons at the top, the bar's one glass menu chooses Everywhere or a tag (and is remembered), and the chosen
/// scope is a grid of light pebbles under its own header: its power button and a brightness slider. Tap a pebble to
/// switch it, hold it for its menu, tap a tag's name for the tag page. The page reads Ghar again whenever Ghar announces
/// a change, so changes made elsewhere show up at once.
struct GharPage: View {
    /// What the page is narrowed to. A tag is held by its id, which survives a rename; the raw value is what is remembered.
    enum Filter: Hashable, RawRepresentable {
        case everywhere
        case tag(String)

        init?(rawValue: String) {
            if rawValue == "everywhere" { self = .everywhere } else if rawValue.hasPrefix("tag:") { self = .tag(String(rawValue.dropFirst(4))) } else { return nil }
        }

        var rawValue: String {
            switch self {
            case .everywhere: "everywhere"
            case .tag(let id): "tag:\(id)"
            }
        }
    }

    let store: GharStore
    /// What the page is narrowed to, shared with the bar's menu.
    @Binding var filter: Filter

    @State private var focused: GharDevice?
    @State private var opened: GharDevice.Tag?
    @State private var filling: GharDevice.Tag?
    @State private var naming = false
    @Namespace private var zoom
    @Environment(\.landscape) private var landscape

    var body: some View {
        Group {
            if landscape {
                GharLandscape(store: store, filter: $filter, focused: $focused, openTag: { opened = $0 }, addLights: { filling = $0 })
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
        .pinnedLeadingTitle("Ghar")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { GharMenu(store: store, filter: $filter) { naming = true } }
        }
        .onChange(of: store.devices) {
            if case .tag(let id) = filter, store.loaded, store.tag(id) == nil { filter = .everywhere }
        }
        .task(id: store.changes) { await store.load() }
    }

    /// The portrait page: the scenes, then the chosen scope's header, brightness and pebbles in one scroll.
    private var portrait: some View {
        let tags = GharLayout.tags(store.devices)
        let set: GharTagSet? = if case .tag(let id) = filter { tags.first { $0.id == id } } else { nil }
        let shown = set?.devices ?? store.devices
        let summary = GharLayout.summary(shown)
        return ScrollView {
            VStack(alignment: .leading, spacing: Spacing.x5) {
                if store.loaded, !store.devices.isEmpty { GharScenes(store: store) }
                if let error = store.error, !store.devices.isEmpty { ProblemLabel(error, font: .callout) }
                if let problem = store.problem { ProblemLabel(problem, font: .callout) }
                if !shown.isEmpty {
                    GharScopeHeader(title: set?.name ?? "Everywhere", summary: summary, tag: set?.tag, zoom: zoom, openTag: { opened = $0 }) { store.setOn($0, shown) }
                    if shown.contains(where: { $0.has("level") }) {
                        LevelBar(summary: summary) { store.setLevel($0, shown) }
                    }
                }
                if !shown.isEmpty {
                    GharPebbles(store: store, devices: shown, tag: set?.tag, open: { focused = $0 }, addLights: { filling = $0 })
                }
                GharPhase(store: store, columns: 3)
            }
            .padding(.horizontal, Spacing.x5)
            .padding(.top, Spacing.x2)
            .padding(.bottom, 88)
            .frame(maxWidth: 820)
            .frame(maxWidth: .infinity)
        }
        .refreshable { await store.load() }
    }
}
