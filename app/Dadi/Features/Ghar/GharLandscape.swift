import SwiftUI

/// Ghar in landscape, a switchboard: one row with the chosen scope's header and power button, its brightness slider and the
/// two scenes, then the light pebbles as wide as the room allows. The bar's glass menu chooses the scope, as in portrait.
/// The light's inspector docks on the trailing edge in place of the sheet and the grid gives it room.
struct GharLandscape: View {
    let store: GharStore
    /// What the bar's menu narrows the devices to.
    @Binding var filter: GharPage.Filter
    /// The light whose inspector is docked; nil leaves the grid the full width.
    @Binding var focused: GharDevice?
    /// Opens a tag's page.
    let openTag: (GharDevice.Tag) -> Void
    /// Opens the sheet that adds lights to a tag.
    let addLights: (GharDevice.Tag) -> Void

    var body: some View {
        HStack(spacing: 0) {
            devices
            if let focused, store.device(focused.id) != nil {
                Rectangle().fill(.rule).frame(width: 1)
                inspector(focused)
            }
        }
        .dadiAnimation(Motion.settle, value: focused?.id)
        .denseDynamicType()
    }

    private var devices: some View {
        let tags = GharLayout.tags(store.devices)
        let set: GharTagSet? = if case .tag(let id) = filter { tags.first { $0.id == id } } else { nil }
        let shown = set?.devices ?? store.devices
        let summary = GharLayout.summary(shown)
        return ScrollView {
            VStack(alignment: .leading, spacing: Spacing.x4) {
                if !shown.isEmpty {
                    let header = GharScopeHeader(title: set?.name ?? "Everywhere", summary: summary, tag: set?.tag, openTag: openTag) { store.setOn($0, shown) }
                    let level = LevelBar(summary: summary) { store.setLevel($0, shown) }
                    let slider = shown.contains { $0.has("level") }
                    if focused == nil {
                        HStack(spacing: Spacing.x4) {
                            header.fixedSize()
                            if slider { level.frame(maxWidth: 320) }
                            Spacer(minLength: 0)
                            GharScenes(store: store, wide: false).fixedSize()
                        }
                    } else {
                        VStack(alignment: .leading, spacing: Spacing.x2) {
                            HStack(spacing: Spacing.x3) {
                                header.fixedSize()
                                Spacer(minLength: 0)
                                GharScenes(store: store, wide: false, iconOnly: true).fixedSize()
                            }
                            if slider { level }
                        }
                    }
                }
                if let error = store.error, !store.devices.isEmpty { ProblemLabel(error, font: .callout) }
                if let problem = store.problem { ProblemLabel(problem, font: .callout) }
                if !shown.isEmpty {
                    GharPebbles(store: store, devices: shown, tag: set?.tag, focused: focused, cell: 116, columns: max(1, min(7, shown.count + (set?.tag == nil ? 0 : 1))), open: { focused = $0 }, addLights: addLights)
                }
                GharPhase(store: store, columns: 5)
            }
            .padding(.horizontal, Spacing.x4)
            .padding(.top, Spacing.x1)
            .padding(.bottom, Spacing.x4)
        }
        .scrollIndicators(.hidden)
        .refreshable { await store.load() }
    }

    private func inspector(_ device: GharDevice) -> some View {
        LightSheet(store: store, deviceId: device.id)
            .id(device.id)
            .frame(width: 330)
            .overlay(alignment: .topTrailing) {
                Button { focused = nil } label: {
                    Image(systemName: "xmark").font(.footnote.weight(.bold)).foregroundStyle(.secondary).frame(width: 36, height: 36).contentShape(.circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close the light")
            }
            .transition(.move(edge: .trailing).combined(with: .opacity))
    }
}
