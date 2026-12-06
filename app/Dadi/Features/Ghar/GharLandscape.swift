import SwiftUI

/// Ghar in landscape, a switchboard: the house line, then every group open with its head, brightness and pebbles as wide as
/// the room allows, widest tag first and the devices with no tag last. All off rides in the bar as in portrait. The light's
/// inspector docks on the trailing edge in place of the sheet and the groups give it room.
struct GharLandscape: View {
    let store: GharStore
    /// The light whose inspector is docked; nil leaves the groups the full width.
    @Binding var focused: GharDevice?
    /// A group's hold menu.
    let menu: (GharHouse.Group) -> [[HoldItem]]
    /// Opens a group's page.
    let openGroup: (String) -> Void
    /// Opens the sheet that adds lights to a tag.
    let addLights: (GharDevice.Tag) -> Void
    /// Opens the new tag sheet with these devices ticked.
    let tagThese: (Set<String>) -> Void

    var body: some View {
        HStack(spacing: 0) {
            groups
            if let focused, store.device(focused.id) != nil {
                Rectangle().fill(.rule).frame(width: 1)
                inspector(focused)
            }
        }
        .dadiAnimation(Motion.settle, value: focused?.id)
        .denseDynamicType()
    }

    private var groups: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.x5) {
                if store.loaded, !store.devices.isEmpty {
                    Text(GharHouse.houseLine(store.devices)).font(.subheadline).foregroundStyle(.secondary)
                }
                if let error = store.error, !store.devices.isEmpty { ProblemLabel(error, font: .callout) }
                if let problem = store.problem { ProblemLabel(problem, font: .callout) }
                ForEach(GharHouse.groups(store.devices)) { group in
                    GharGroupSection(store: store, group: group, cell: 116, focused: focused, menu: menu(group), openGroup: { openGroup(group.id) }, openDevice: { focused = $0 }, addLights: addLights) {
                        tagThese(Set(group.devices.map(\.id)))
                    }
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
                    Image(systemName: "xmark").font(.footnote.weight(.bold)).foregroundStyle(.secondary).frame(width: 44, height: 44).contentShape(.circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close the light")
            }
            .transition(.move(edge: .trailing).combined(with: .opacity))
    }
}
