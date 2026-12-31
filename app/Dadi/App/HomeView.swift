import SwiftUI

/// Home: dadi's pages in the dock, with Agents and every agent thread
/// live from Hath, and the drawer beside them (PhoneHome). Home builds the domain stores and owns the event streams
/// that keep them current.
struct HomeView: View {
    /// The page Home shows.
    enum Page: Hashable {
        case dadi
        case thread(String)
        case planner
        case ghar
        case chaavi
        case system

        /// The dock tab the page belongs to; a thread is Dadi's.
        var tab: Tab {
            switch self {
            case .dadi, .thread: .dadi
            case .planner: .planner
            case .ghar: .ghar
            case .chaavi: .chaavi
            case .system: .system
            }
        }

        var isThread: Bool {
            if case .thread = self { true } else { false }
        }

        /// Whether going from this page to `next` swaps one thread for another (the split view's detail, a notice's thread):
        /// the new thread takes the old one's place at once, so nothing of the old one (its helper pins, its status pill)
        /// lingers on screen while it fades out.
        func swapsThread(for next: Page) -> Bool { isThread && next.isThread && self != next }
    }

    /// The dock's five tabs.
    enum Tab: Hashable {
        case dadi, planner, ghar, chaavi, system

        /// The page a tab opens on.
        var home: Page {
            switch self {
            case .dadi: .dadi
            case .planner: .planner
            case .ghar: .ghar
            case .chaavi: .chaavi
            case .system: .system
            }
        }
    }

    /// False while dadi is out of reach and Home shows what it last reported.
    let online: Bool
    @State private var stores: DomainStores

    @State private var page: Page = .dadi
    /// Bumped each time the app comes forward, which reopens the event streams
    /// at once instead of trusting a connection iOS may have dropped.
    @State private var stream = 0
    @Environment(\.scenePhase) private var scenePhase

    init(services: Services, online: Bool) {
        self.online = online
        _stores = State(initialValue: DomainStores(services: services, webOutbox: WebStore.outboxFile, fileDrafts: FilesStore.draftsFolder))
    }

    var body: some View {
        PhoneHome(online: online, page: $page)
            .domainStores(stores)
            .environment(\.tabPopover) { AnyView(WebAreaSheet(store: $0, area: $1.area, online: online, opening: $1.id)) }
            .task { await stores.threads.load() }
            .task(id: stream) { await stores.follow() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { stream += 1 }
            }
    }
}
