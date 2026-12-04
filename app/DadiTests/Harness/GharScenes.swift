import SwiftUI
@testable import Khisso

/// Sets the remembered Ghar scope before its content mounts, so a scene opens narrowed to a tag or on everything.
struct GharScopeHost<Content: View>: View {
    let scope: String
    @ViewBuilder let content: () -> Content
    @State private var ready = false
    var body: some View {
        Group { if ready { content() } else { Color.clear } }
            .task {
                UserDefaults.standard.set(scope, forKey: "ghar.scope")
                ready = true
            }
    }
}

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

/// The Ghar page that sets the evening five seconds after it mounts, so frames shot around that moment show the pebbles' rings and tints animating.
struct GharMotionHost: View {
    let services: Services
    @State private var filter = GharPage.Filter.everywhere
    var body: some View {
        GharHost(store: GharStore(ghar: services.ghar, notices: Notices())) { store in
            NavigationStack { GharPage(store: store, filter: $filter).fieldGround() }
                .task {
                    try? await Task.sleep(for: .seconds(5))
                    store.evening()
                }
        }
    }
}

/// A tag's page in its own navigation stack, as Ghar pushes it.
struct GharTagHost: View {
    let services: Services
    let tagId: String
    var body: some View {
        GharHost(store: GharStore(ghar: services.ghar, notices: Notices())) { store in
            NavigationStack { TagPage(store: store, tagId: tagId) }
        }
    }
}

extension Scenes {
    /// Every Ghar state: the page over the real snapshot or the fixtures, lit, coloured, dim and unreachable lights, a tag, a
    /// light's sheet, the menu, empty, loading, failed, offline, dark and at accessibility size.
    @MainActor
    static func ghar(_ services: Services) -> [Scene] {
        func page(_ mode: String = "ok", scope: String = "everywhere", online: Bool = true) -> some View {
            ScenarioHost(scenario: "normal", ghar: mode) { GharScopeHost(scope: scope) { ShellHost(services: services, page: .ghar, online: online) } }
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
            shot("gharColorsDark", wait: 8, dark: true) { page("colors") },
            shot("gharXXL", type: .accessibility2) { page("colors") },
            shot("gharMotion", wait: 4, steps: [Step(tap: "", shot: "gharMotionA", wait: 1.15), Step(tap: "", shot: "gharMotionB", wait: 0.3), Step(tap: "", shot: "gharMotionC", wait: 1.6)]) { ScenarioHost(scenario: "normal", ghar: "colors") { GharMotionHost(services: services) } },
            shot("gharMenu", steps: [Step(tap: "Show", shot: "gharMenuOpen", wait: 1.5)]) { page("colors") },
            shot("gharTag") { page("colors", scope: "tag:t2") },
            shot("gharEmpty") { page("empty") },
            shot("gharFail") { page("fail") },
            shot("gharLoading", wait: 3) { page("hang") },
            shot("gharOffline") { page("colors", online: false) },
            shot("tag") { ScenarioHost(scenario: "normal", ghar: "colors") { GharTagHost(services: services, tagId: "t1") } },
            shot("tagDark", dark: true) { ScenarioHost(scenario: "normal", ghar: "colors") { GharTagHost(services: services, tagId: "t1") } },
            shot("tagXXL", type: .accessibility2) { ScenarioHost(scenario: "normal", ghar: "colors") { GharTagHost(services: services, tagId: "t1") } },
            shot("lightSheet") { ScenarioHost(scenario: "normal", ghar: "colors") { GharSheetHost(services: services, deviceId: "d2") } },
            shot("lightSheetDark", dark: true) { ScenarioHost(scenario: "normal", ghar: "colors") { GharSheetHost(services: services, deviceId: "d2") } },
            shot("lightSheetXXL", type: .accessibility2) { ScenarioHost(scenario: "normal", ghar: "colors") { GharSheetHost(services: services, deviceId: "d2") } },
            shot("lightSheetOffline") { ScenarioHost(scenario: "normal", ghar: "colors") { GharSheetHost(services: services, deviceId: "d5") } },
        ] + [
            landscape(services, "landscapeGharColors", dark: false, inspect: false),
            landscape(services, "landscapeGharColorsDark", dark: true, inspect: false),
            landscape(services, "landscapeGharColorsLight", dark: false, inspect: true),
        ]
    }

    @MainActor
    private static func landscape(_ services: Services, _ name: String, dark: Bool, inspect: Bool) -> Scene {
        let view = ScenarioHost(scenario: "normal", ghar: "colors") { GharLandscapeHost(services: services, inspect: inspect) }
        return Scene(name: name, view: dark ? AnyView(DarkHost { view }) : AnyView(view), wait: 8, landscape: true)
    }
}
