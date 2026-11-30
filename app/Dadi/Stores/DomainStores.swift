import SwiftUI

/// Every domain store, built once from the joined device's `Services` and placed in the environment, so a view reads the
/// store of its domain with `@Environment(ThreadsStore.self)` and never holds a client.
@MainActor
final class DomainStores {
    let threads: ThreadsStore
    let agents: AgentsStore
    let planner: PlannerStore
    let ghar: GharStore
    let chaavi: ChaaviStore
    let system: SystemStore
    let files: FilesStore
    let toaster: Toaster
    /// The asks to schedule a Someday task, kept for the app so a guard outlives the sheet.
    let somedayAsks: SomedayAsks
    private let events: EventRouter

    /// - Parameter toaster: where Ghar's refused commands appear.
    init(services: Services, toaster: Toaster) {
        threads = ThreadsStore(hath: services.hath, seeded: true)
        agents = AgentsStore(hath: services.hath, seeded: true)
        planner = PlannerStore(yaad: services.yaad)
        ghar = GharStore(ghar: services.ghar, toaster: toaster)
        chaavi = ChaaviStore(chaavi: services.chaavi, remember: .standard)
        system = SystemStore(nas: services.nas)
        files = FilesStore(nas: services.nas)
        self.toaster = toaster
        somedayAsks = SomedayAsks(threads: threads, toaster: toaster)
        events = EventRouter(hath: services.hath, threads: threads, agents: agents)
    }

    /// Follows every service's event stream until cancelled.
    func follow() async {
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.events.follow() }
            group.addTask { await self.planner.follow() }
            group.addTask { await self.ghar.follow() }
            group.addTask { await self.chaavi.follow() }
            group.addTask { await self.system.follow() }
        }
    }
}

extension View {
    /// Places every domain store in the environment.
    func domainStores(_ stores: DomainStores) -> some View {
        self
            .environment(stores.threads)
            .environment(stores.agents)
            .environment(stores.planner)
            .environment(stores.ghar)
            .environment(stores.chaavi)
            .environment(stores.system)
            .environment(stores.files)
            .environment(stores.toaster)
            .environment(stores.somedayAsks)
    }
}
