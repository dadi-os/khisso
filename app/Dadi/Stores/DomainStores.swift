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
    let web: WebStore
    /// What the owner can take back, by a shake: one ledger for the app, which the stores and pages record into.
    let undo: UndoLedger
    /// The asks to schedule a Someday task, kept for the app so a guard outlives the sheet.
    let somedayAsks: SomedayAsks
    private let events: EventRouter

    /// - Parameters:
    ///   - undo: the app's undo ledger; a test passes one over its own undo manager.
    ///   - webOutbox: where the browser's waiting changes are kept between runs; nil keeps them in memory (tests, the harness).
    ///   - fileDrafts: where unsaved words of edited files are kept between runs; nil keeps them in memory.
    init(services: Services, undo: UndoLedger = UndoLedger(), webOutbox: URL? = nil, fileDrafts: URL? = nil) {
        self.undo = undo
        threads = ThreadsStore(hath: services.hath, seeded: true)
        agents = AgentsStore(hath: services.hath, seeded: true)
        planner = PlannerStore(yaad: services.yaad)
        ghar = GharStore(ghar: services.ghar, undo: undo)
        chaavi = ChaaviStore(chaavi: services.chaavi, remember: .standard, identities: CredentialIdentities(chaavi: services.chaavi))
        system = SystemStore(nas: services.nas)
        files = FilesStore(nas: services.nas, undo: undo, drafts: fileDrafts)
        web = WebStore(nas: services.nas, chaavi: services.chaavi, vault: chaavi.vault, outbox: webOutbox, undo: undo)
        somedayAsks = SomedayAsks(threads: threads)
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
            group.addTask { await self.web.follow() }
            group.addTask { await self.files.follow() }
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
            .environment(stores.web)
            .environment(stores.undo)
            .environment(stores.somedayAsks)
    }
}
