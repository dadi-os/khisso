import SwiftUI
import UIKit
@testable import Khisso

/// The height of the tab bar that a scene mounted without Home stands in for.
enum LandscapeHostBar {
    static let height: CGFloat = 56
}

/// Home on `page` with the Planner starting at `route`, built as Home builds it.
struct LandscapeShellHost: View {
    let services: Services
    @State var page: HomeView.Page
    var route = PlannerRoute()

    var body: some View {
        StoreHost(services: services) { stores, toaster in
            PhoneHome(toaster: toaster, online: true, page: $page, route: route)
                .task { await stores.threads.load() }
        }
    }
}

/// The Ghar landscape page with a light's inspector docked on its first dimmable light.
struct GharLandscapeHost: View {
    let services: Services
    var inspect = true

    var body: some View {
        GharHost(store: GharStore(ghar: services.ghar, toaster: Toaster())) { store in
            GharLandscapeScene(store: store, inspect: inspect)
        }
    }
}

/// The page and the light it inspects, once the store has loaded.
private struct GharLandscapeScene: View {
    let store: GharStore
    let inspect: Bool
    @State private var focused: GharDevice?
    @State private var filter = GharPage.Filter.everywhere

    var body: some View {
        GharLandscape(store: store, filter: $filter, focused: $focused, openTag: { _ in }, newTag: {}, addLights: { _ in })
            .safeAreaPadding(.bottom, LandscapeHostBar.height)
            .task {
                try? await Task.sleep(for: .seconds(3))
                if inspect { focused = store.devices.first { $0.has("level") && $0.online } ?? store.devices.first }
            }
    }
}

