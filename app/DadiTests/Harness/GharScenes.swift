import SwiftUI
@testable import Khisso

/// A light's sheet over the Ghar page, presented as the page presents it.
struct GharSheetHost: View {
    let services: Services
    let deviceId: String
    var body: some View {
        GharHost(store: GharStore(ghar: services.ghar, notices: Notices())) { store in
            Color.clear.sheet(isPresented: .constant(true)) {
                LightSheet(store: store, deviceId: deviceId).presentationDetents([.medium, .large])
            }
        }
    }
}

/// The Ghar page that turns everything off five seconds after it mounts, so frames shot around that moment show the pebbles'
/// rings and tints, the power buttons and the house line animating.
struct GharMotionHost: View {
    let services: Services
    var body: some View {
        GharHost(store: GharStore(ghar: services.ghar, notices: Notices())) { store in
            NavigationStack { GharPage(store: store).fieldGround() }
                .task {
                    try? await Task.sleep(for: .seconds(5))
                    store.allOff()
                }
        }
    }
}

/// A group's page in its own navigation stack, as Ghar pushes it: a tag's, or the untagged devices'.
struct GharTagHost: View {
    let services: Services
    let tagId: String
    var body: some View {
        GharHost(store: GharStore(ghar: services.ghar, notices: Notices())) { store in
            NavigationStack { TagPage(store: store, groupId: tagId) }
        }
    }
}

extension Scenes {
    /// Every Ghar state, light and dark, over fixtures: the house by tag laid open (few tags) and as rows (many), lit,
    /// coloured, dim, mixed and unreachable lights, other kinds of device, the untagged group, a tag's page, a light's sheet,
    /// empty, loading, failed, offline, and at accessibility size.
    @MainActor
    static func ghar(_ services: Services) -> [Scene] {
        func page(_ mode: String = "ok", online: Bool = true) -> some View {
            ScenarioHost(scenario: "normal", ghar: mode) { ShellHost(services: services, page: .ghar, online: online) }
        }
        func group(_ mode: String, _ id: String) -> some View {
            ScenarioHost(scenario: "normal", ghar: mode) { GharTagHost(services: services, tagId: id) }
        }
        /// A still each second while the page rehearses an opening and its way back (GharRehearsal), long enough for a screen
        /// recording of the simulator to hold the whole move: `<name>-NN`.
        func frames(_ name: String) -> [Step] {
            (0..<14).map { Step(tap: "", shot: String(format: "\(name)-%02d", $0), wait: 1) }
        }
        func shot(_ name: String, wait: TimeInterval = 5, dark: Bool = false, type: DynamicTypeSize? = nil, steps: [Step] = [], @ViewBuilder _ view: () -> some View) -> Scene {
            let sized = AnyView(view().dynamicTypeSize(type ?? .large))
            return Scene(name: name, view: dark ? AnyView(DarkHost { sized }) : sized, wait: wait, steps: steps)
        }
        return [
            shot("ghar") { page() },
            shot("gharDark", wait: 8, dark: true) { page() },
            shot("gharColors") { page("colors") },
            shot("gharPressed") { page("colors").environment(\.holdCardShown, true) },
            shot("gharPressedDark", wait: 8, dark: true) { page("colors").environment(\.holdCardShown, true) },
            shot("gharKindsPressed") { page("kinds").environment(\.holdCardShown, true) },
            shot("gharKindsPressedDark", wait: 8, dark: true) { page("kinds").environment(\.holdCardShown, true) },
            shot("gharColorsDark", wait: 8, dark: true) { page("colors") },
            shot("gharXXL", type: .accessibility2) { page("colors") },
            shot("gharMotion", wait: 4, steps: [Step(tap: "", shot: "gharMotionA", wait: 1.15), Step(tap: "", shot: "gharMotionB", wait: 0.3), Step(tap: "", shot: "gharMotionC", wait: 1.6)]) { ScenarioHost(scenario: "normal", ghar: "colors") { GharMotionHost(services: services) } },
            shot("gharOpen", wait: 6, steps: frames("gharOpen")) { page("colors").environment(\.gharRehearsal, "t1") },
            shot("gharOpenKinds", wait: 6, steps: frames("gharOpenKinds")) { page("kinds").environment(\.gharRehearsal, "k1") },
            shot("gharOpenLight", wait: 6, steps: frames("gharOpenLight")) { page("kinds").environment(\.gharRehearsal, "light e1") },
            shot("gharOpenDark", wait: 6, dark: true, steps: frames("gharOpenDark")) { page("kinds").environment(\.gharRehearsal, "k1") },
            shot("gharKinds") { page("kinds") },
            shot("gharKindsDark", wait: 8, dark: true) { page("kinds") },
            shot("gharMany") { page("many") },
            shot("gharManyDark", wait: 8, dark: true) { page("many") },
            shot("gharManyXXL", type: .accessibility2) { page("many") },
            shot("gharEmpty") { page("empty") },
            shot("gharEmptyDark", dark: true) { page("empty") },
            shot("gharFail") { page("fail") },
            shot("gharFailDark", dark: true) { page("fail") },
            shot("gharLoading", wait: 3) { page("hang") },
            shot("gharLoadingDark", wait: 3, dark: true) { page("hang") },
            shot("gharOffline") { page("colors", online: false) },
            shot("gharOfflineDark", dark: true) { page("colors", online: false) },
            shot("tag") { group("colors", "t1") },
            shot("tagDark", dark: true) { group("colors", "t1") },
            shot("tagXXL", type: .accessibility2) { group("colors", "t1") },
            shot("tagKinds") { group("kinds", "k1") },
            shot("tagKindsDark", dark: true) { group("kinds", "k1") },
            shot("untagged") { group("colors", "untagged") },
            shot("untaggedDark", dark: true) { group("colors", "untagged") },
            shot("lightSheet") { ScenarioHost(scenario: "normal", ghar: "colors") { GharSheetHost(services: services, deviceId: "d2") } },
            shot("lightSheetDark", dark: true) { ScenarioHost(scenario: "normal", ghar: "colors") { GharSheetHost(services: services, deviceId: "d2") } },
            shot("lightSheetXXL", type: .accessibility2) { ScenarioHost(scenario: "normal", ghar: "colors") { GharSheetHost(services: services, deviceId: "d2") } },
            shot("lightSheetOffline") { ScenarioHost(scenario: "normal", ghar: "colors") { GharSheetHost(services: services, deviceId: "d5") } },
            shot("lightSheetLost") { ScenarioHost(scenario: "normal", ghar: "kinds") { GharSheetHost(services: services, deviceId: "e5") } },
            shot("lightSheetLostDark", dark: true) { ScenarioHost(scenario: "normal", ghar: "kinds") { GharSheetHost(services: services, deviceId: "e5") } },
        ] + [
            landscape(services, "landscapeGharColors", dark: false, inspect: false),
            landscape(services, "landscapeGharColorsDark", dark: true, inspect: false),
            landscape(services, "landscapeGharColorsLight", dark: false, inspect: true),
            landscape(services, "landscapeGharColorsInspectDark", dark: true, inspect: true),
        ]
    }

    @MainActor
    private static func landscape(_ services: Services, _ name: String, dark: Bool, inspect: Bool) -> Scene {
        let view = ScenarioHost(scenario: "normal", ghar: "colors") { GharLandscapeHost(services: services, inspect: inspect) }
        return Scene(name: name, view: dark ? AnyView(DarkHost { view }) : AnyView(view), wait: 8, landscape: true)
    }
}
