import SwiftUI
import UIKit
@testable import Khisso

/// Writes the fixture scenario before mounting its content, so every request of the scene reads that scenario.
struct ScenarioHost<Content: View>: View {
    let scenario: String
    /// How the box answers GET /status: `ok`, `flaky` or `dead`.
    var nas = "ok"
    var planner = "busy"
    /// How Ghar answers: `ok`, `colors`, `empty`, `fail` or `hang`.
    var ghar = "ok"
    /// How many agents are live in Now, from a roster modelled on the real one (see `Fixtures+Roster.swift`); nil keeps the default agents.
    var roster: String?
    /// How Hath answers in place of hath.txt (`woken`: another agent started the work after the agent's answer); nil reads the file.
    var hath: String?
    @ViewBuilder let content: () -> Content
    @State private var ready = false
    var body: some View {
        Group {
            if ready { content() } else { Color.clear }
        }
        .task {
            try? scenario.write(toFile: "\(shotsDir)/../scenario.txt", atomically: true, encoding: .utf8)
            try? nas.write(toFile: "\(shotsDir)/../nas.txt", atomically: true, encoding: .utf8)
            try? planner.write(toFile: "\(shotsDir)/../planner.txt", atomically: true, encoding: .utf8)
            try? ghar.write(toFile: "\(shotsDir)/../ghar.txt", atomically: true, encoding: .utf8)
            try? (roster ?? "").write(toFile: "\(shotsDir)/../roster.txt", atomically: true, encoding: .utf8)
            HarnessState.hathOverride = hath
            HarnessState.paused = false
            HarnessState.statusReads = 0
            ready = true
        }
    }
}

/// Builds the domain stores for a scene over `services`, as Home does, and places them in the environment.
struct StoreHost<Content: View>: View {
    @State private var stores: DomainStores
    var follow = true
    @ViewBuilder let content: (DomainStores) -> Content

    init(services: Services, follow: Bool = true, @ViewBuilder content: @escaping (DomainStores) -> Content) {
        // `-fileDrafts`: unsaved words are kept on disk between launches, as in the app, to show them outliving it.
        _stores = State(initialValue: DomainStores(services: services, fileDrafts: CommandLine.arguments.contains("-fileDrafts") ? FilesStore.draftsFolder : nil))
        self.follow = follow
        self.content = content
    }

    var body: some View {
        content(stores)
            .domainStores(stores)
            .environment(\.tabPopover) { AnyView(WebAreaSheet(store: $0, area: $1.area, online: true, opening: $1.id)) }
            .environment(Push())
            .task { if follow { await stores.follow() } }
    }
}

/// A task sheet on a fixture task of `kind`, with `status` forced.
struct TaskSheetHost: View {
    let services: Services
    let kind: String
    let status: String
    @State private var task: NasTask?
    @State private var presented = true
    var body: some View {
        Color.boneRaised.ignoresSafeArea()
            .task { await reload() }
            .sheet(isPresented: $presented) {
                if let task {
                    StoreHost(services: services, follow: false) { _ in
                        TaskSheet(task: task, owner: task.owner) { await reload() }
                    }
                }
            }
    }

    /// Reads the task as the box reports it now: `status` until the box says it is paused.
    private func reload() async {
        let all = (try? await services.nas.tasks()) ?? []
        guard let base = all.first(where: { $0.kind == kind && ($0.resource != nil || $0.tab != nil) }) else { return }
        let reported = base.status == "paused" ? "paused" : status
        let json = #"{"task":"\#(base.task)","kind":"\#(kind)","owner":"\#(base.owner)","purpose":"\#(base.purpose.replacingOccurrences(of: "\"", with: "'"))","status":"\#(reported)","resource":"\#(base.resource ?? "")","tab":"\#(base.tab ?? "")","state":"\#(base.state.replacingOccurrences(of: "\"", with: "'"))","last_activity":"2026-11-02T10:00:00Z"}"#
        task = try? ServiceJSON.decoder.decode(NasTask.self, from: Data(json.utf8))
    }
}

/// Talk to Dadi's composer over a page, in a socket drawn as the dock's, driven through one send of `words`.
struct RouterHost: View {
    let services: Services
    let words: String
    let send: Bool
    let compose: Bool
    var mode = "ok"
    @State private var dock = RouterDock()
    @State private var stage = ComposerStage()
    var body: some View {
        StoreHost(services: services, follow: false) { stores in
            scene(stores)
        }
    }

    private func scene(_ stores: DomainStores) -> some View {
        ZStack(alignment: .bottom) {
            FieldBloom()
            DockAccessory(stage: stage).frame(height: 48).glassEffect(.regular, in: .capsule).padding(.horizontal, 16).padding(.bottom, 100)
        }
        .overlay { HomeComposer(stage: stage, router: dock, thread: nil, routing: dock.sending, online: true, sendToRouter: {}) }
        .task {
            try? mode.write(toFile: "\(shotsDir)/../router.txt", atomically: true, encoding: .utf8)
            dock.draft = words
            if compose { dock.compose() }
            if send { dock.send(threads: stores.threads, files: stores.files, sent: { _ in }) }
        }
    }
}

/// The composer's row in each of its states on the field: seated in the dock empty and with words, then lifted empty, with
/// words, sending, and as Talk to Dadi's.
struct ComposerFormsHost: View {
    @State private var empty = ""
    @State private var words = "Can you move the review to Thursday?"
    @State private var files: [DraftFile] = []
    @State private var problem: String?
    @FocusState private var focused: Bool
    var body: some View {
        VStack(spacing: 24) {
            row($empty, open: false).glassEffect(.regular, in: .capsule)
            row($words, open: false).glassEffect(.regular, in: .capsule)
            row($empty, open: true)
            row($words, open: true)
            row($words, open: true, busy: true)
            row($empty, open: true, mark: true)
            row($words, open: true, mark: true)
        }
        .padding(16)
        .frame(maxHeight: .infinity, alignment: .bottom)
        .background { FieldBloom() }
    }

    private func row(_ text: Binding<String>, open: Bool, busy: Bool = false, mark: Bool = false) -> some View {
        ComposerRow(text: text, files: $files, prompt: mark ? "Talk to Dadi" : "Message cs-101-specialist\u{2026}", label: "Message", subject: "", mark: mark, working: false, busy: busy,
                    enabled: true, open: open, morph: open ? 1 : 0, minHeight: open ? ComposerPlacement.rowHeight : 48, focused: $focused, problem: $problem) {}
    }
}

/// Opens a thread the way an agent card does: the messages are read first, then the thread is pushed with them.
struct PreloadedThreadHost: View {
    let services: Services
    let agentId: String
    @State private var page: HomeView.Page = .dadi

    var body: some View {
        StoreHost(services: services) { stores in
            PhoneHome(online: true, page: $page)
                .task { await stores.threads.load() }
                .task {
                    await stores.threads.preloadThread(agentId: agentId)
                    page = .thread(agentId)
                }
        }
    }
}

/// A thread whose agent changes state mid-scene, so the live pill is seen moving between working and waiting, landing in
/// the thread as its block, or taking the block back up when the agent is woken: it opens as `start`, and each phase,
/// `after` seconds on, makes Hath answer as `hath`. Presence moves first and the newest page is read after, as live, except
/// into idle, where the page is read first and the roster follows.
struct PillPhasesHost: View {
    let services: Services
    let start: String
    let phases: [(after: Double, hath: String)]
    @State private var page: HomeView.Page = .thread("cs-101-specialist")

    @State private var ready = false

    init(services: Services, start: String = "working", phases: [(after: Double, hath: String)] = [(4, "idle")]) {
        (self.services, self.start, self.phases) = (services, start, phases)
    }

    var body: some View {
        if ready { shell } else { Color.clear.task { HarnessState.hathOverride = start; ready = true } }
    }

    private var shell: some View {
        StoreHost(services: services) { stores in
            PhoneHome(online: true, page: $page)
                .task { await stores.threads.load() }
                .task {
                    for phase in phases {
                        try? await Task.sleep(for: .seconds(phase.after))
                        HarnessState.hathOverride = phase.hath
                        if phase.hath == "idle" {
                            await stores.agents.apply(.workChanged(agentId: "cs-101-specialist"))
                            try? await Task.sleep(for: .seconds(0.8))
                            await stores.agents.refresh()
                        } else {
                            await stores.agents.refresh()
                            try? await Task.sleep(for: .seconds(0.3))
                            await stores.agents.apply(.workChanged(agentId: "cs-101-specialist"))
                        }
                    }
                }
        }
    }
}

/// Mounts the phone shell on one page, as HomeView does, with its stores.
struct ShellHost: View {
    let services: Services
    @State var page: HomeView.Page
    var routing = false
    var online = true
    /// Drafts already typed, for a scene that shows one.
    var drafts = ThreadDrafts()

    var body: some View {
        StoreHost(services: services) { stores in
            PhoneHome(online: online, page: $page, drafts: drafts)
                .task {
                    try? (routing ? "running" : "ok").write(toFile: "\(shotsDir)/../router.txt", atomically: true, encoding: .utf8)
                    await stores.threads.loadRouter()
                }
                .task { await stores.threads.load() }
        }
    }
}

/// What a Planner scene opens once the page has loaded.
enum PlannerOpen {
    case due
    case goTo
    case someday
    case more
    case plan(String)
    case task(String)
    /// Answers Attended on the plan with this id, for a scene whose write fails.
    case attend(String)
    /// Ticks the task with this id and opens the Checklist, for a scene whose write fails.
    case tick(String)
}

/// The Planner page on the field, as its tab shows it, on the day `offset` days from today, with `open` opened over it.
struct PlannerHost: View {
    let services: Services
    var online = true
    var offset = 0
    var open: PlannerOpen?
    /// Points to the hour, as a pinch would have left them; nil for the default.
    var scale: Double?

    var body: some View {
        StoreHost(services: services) { stores in
            PlannerFrame(store: stores.planner, online: online, offset: offset, open: open)
                .defaultAppStorage(Self.defaults(scale))
        }
    }

    /// Settings of the scene's own, holding its scale.
    private static func defaults(_ scale: Double?) -> UserDefaults {
        let name = "planner.scene.\(scale ?? 0)"
        let defaults = UserDefaults(suiteName: name) ?? .standard
        defaults.removePersistentDomain(forName: name)
        if let scale { defaults.set(scale, forKey: "planner.hourHeight") }
        return defaults
    }
}

/// The page behind `PlannerHost`, with the model the scene drives.
private struct PlannerFrame: View {
    let online: Bool
    let offset: Int
    let open: PlannerOpen?
    @State private var model: PlannerModel
    @State private var reselect = TabReselect()

    init(store: PlannerStore, online: Bool, offset: Int, open: PlannerOpen?) {
        (self.online, self.offset, self.open) = (online, offset, open)
        let actions = PlannerActions(store: store, undo: UndoLedger(), message: { _, _ in }, reachable: { _ in true }, nameOf: { $0 })
        _model = State(initialValue: PlannerModel(store: store, actions: actions))
    }

    var body: some View {
        NavigationStack {
            PlannerPage(model: model, online: online).fieldGround()
        }
        .environment(reselect)
        .task {
            if offset != 0, let day = Calendar.current.date(byAdding: .day, value: offset, to: model.clock.today) { model.show(day) }
            try? await Task.sleep(for: .seconds(3))
            let actions = model.actions
            let tasks = model.dayTasks.values.flatMap { $0 }
            switch open {
            case .due: actions.sheet = .due
            case .goTo: actions.sheet = .goTo
            case .someday: actions.sheet = .someday
            case .more: actions.sheet = .more
            case .plan(let id): if let plan = model.plans.first(where: { $0.id == id }) { actions.sheet = .plan(plan) }
            case .task(let id): if let task = tasks.first(where: { $0.id == id }) { actions.sheet = .task(task) }
            case .attend(let id): if let plan = model.plans.first(where: { $0.id == id }) { actions.setAttended(true, on: plan) }
            case .tick(let id):
                if let task = tasks.first(where: { $0.id == id }) { actions.tick(task, done: true) }
                actions.sheet = .due
            case nil: break
            }
        }
    }
}

/// Runs its content with the device clock at `hour` o'clock, by picking the fixed-offset zone where it is that hour now,
/// so a scene's "now" sits among its plans whenever the harness runs.
struct ClockHost<Content: View>: View {
    let hour: Int
    @ViewBuilder let content: () -> Content
    var body: some View {
        ZoneHost(zone: Self.zone(hour: hour), content: content)
    }
    static func zone(hour: Int) -> String {
        let utc = Calendar(identifier: .gregorian).dateComponents(in: TimeZone(identifier: "UTC")!, from: .now).hour!
        var offset = (hour - utc + 24) % 24
        if offset > 14 { offset -= 24 }
        return offset == 0 ? "Etc/GMT" : offset > 0 ? "Etc/GMT-\(offset)" : "Etc/GMT+\(-offset)"
    }
}

/// Runs its content in the dark appearance.
struct DarkHost<Content: View>: View {
    @ViewBuilder let content: () -> Content
    var body: some View { content().preferredColorScheme(.dark) }
}

/// The Chaavi page over a vault answering as `mode` says (see `Fixtures.vaultMode`), with Face ID stubbed to succeed so a scene
/// can show the unlocked gate and copy states; stub values stand in for secrets, never a real one.
struct ChaaviModeHost: View {
    let services: Services
    let mode: String
    var unlocked = false
    @State private var store: ChaaviStore?

    var body: some View {
        Group {
            if let store { NavigationStack { ChaaviPage(store: store, creating: .constant(false)).fieldGround() } }
        }
        .onDisappear {
            if Fixtures.vaultMode == mode { try? "ok".write(toFile: "\(shotsDir)/../vault.txt", atomically: true, encoding: .utf8) }
        }
        .task {
            try? mode.write(toFile: "\(shotsDir)/../vault.txt", atomically: true, encoding: .utf8)
            let made = ChaaviStore(chaavi: services.chaavi, vault: VaultLock(confirm: {}))
            if unlocked { try? await made.vault.unlock() }
            store = made
        }
    }
}

/// The Chaavi page over a vault holding one item of every type Chaavi stores.
struct ChaaviTypesHost: View {
    let services: Services
    @State private var ready = false
    var body: some View {
        Group {
            if ready { ShellHost(services: services, page: .chaavi) } else { Color.clear }
        }
        .task {
            try? "types".write(toFile: "\(shotsDir)/../vault.txt", atomically: true, encoding: .utf8)
            ready = true
        }
        .onDisappear {
            try? "ok".write(toFile: "\(shotsDir)/../vault.txt", atomically: true, encoding: .utf8)
        }
    }
}

/// A loaded Ghar store around a Ghar view.
struct GharHost<Content: View>: View {
    @State var store: GharStore
    let content: (GharStore) -> Content
    var body: some View {
        content(store)
            .background { FieldBloom() }
            .task { await store.load() }
    }
}

/// A loaded Chaavi store around a Chaavi view.
struct ChaaviHost<Content: View>: View {
    @State var store: ChaaviStore
    let content: (ChaaviStore) -> Content
    var body: some View {
        content(store)
            .task { await store.load() }
    }
}

/// The System page on its own, scrolled to its tasks once it has loaded.
struct SystemFocusHost: View {
    let services: Services
    /// The section scrolled to the top.
    var to: SystemPage.Section = .tasks
    @State private var focus: SystemPage.Section?

    var body: some View {
        StoreHost(services: services) { stores in
            SystemPage(store: stores.system, focus: $focus, nameOf: { $0 }, online: true)
                .padding(.top, 60)
                .background { FieldBloom() }
                .task {
                    try? await Task.sleep(for: .seconds(3))
                    focus = to
                }
        }
    }
}

/// System with its Browser section, as the shell composes it.
struct WebSectionHost: View {
    let services: Services
    var online = true

    var body: some View {
        StoreHost(services: services) { stores in
            NavigationStack {
                SystemPage(store: stores.system, focus: .constant(nil), nameOf: { $0 }, online: online, browser: AnyView(WebSection(store: stores.web, online: online)))
                    .fieldGround()
            }
        }
    }
}

/// A workspace's popover over the field, as a row of System's Browser section pulls it up; `opening` starts on that tab's page.
struct WebAreaHost: View {
    let services: Services
    var area: WebArea = .workspace("w-1")
    var opening: String?
    var online = true
    /// A line said at the popover's foot, as after a deletion or a pin update; nil says nothing.
    var notice: WebNotice?
    @State private var presented = true

    var body: some View {
        StoreHost(services: services) { stores in
            Color.clear.fieldGround()
                .task {
                    await stores.web.load()
                    if let notice { stores.web.say(notice.message, action: notice.action) }
                }
                .sheet(isPresented: $presented) { WebAreaSheet(store: stores.web, area: area, online: online, opening: opening) }
        }
    }
}

/// Runs its content with the device in another time zone, as after a flight.
struct ZoneHost<Content: View>: View {
    let zone: String
    @ViewBuilder let content: () -> Content
    @State private var ready = false
    var body: some View {
        Group { if ready { content() } else { Color.clear } }
            .task {
                setenv("TZ", zone, 1)
                tzset()
                CFTimeZoneResetSystem()
                NSTimeZone.default = TimeZone(identifier: zone)!
                ready = true
            }
    }
}

/// The router composer over Agents, opened with a session's words.
struct ComposeHost: View {
    let services: Services
    let online: Bool
    @State private var page = HomeView.Page.dadi
    var body: some View {
        StoreHost(services: services) { stores in
            PhoneHome(online: online, page: $page)
                .task { await stores.threads.load() }
        }
    }
}

/// The agent sheet over the roster Home would hold; `tall` shrinks a long sheet to show all of it.
struct AgentSheetHost: View {
    let services: Services
    var tall = false

    var body: some View {
        StoreHost(services: services) { stores in
            let sheet = AgentSheet(agentId: "cs-101-specialist", selectAgent: { _ in }, openThread: { _ in })
                .task { await stores.agents.refresh() }
            if tall {
                sheet.frame(width: 393, height: 1900).scaleEffect(0.45, anchor: .topLeading).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else {
                sheet
            }
        }
    }
}

/// The mark screen of a connection held at `state` (failed, off), with its power and Forget.
struct MarkHost: View {
    let state: Connection.State
    @State private var connection: Connection
    @Namespace private var wordmark

    init(state: Connection.State) {
        self.state = state
        _connection = State(initialValue: Connection(showing: state))
    }

    var body: some View { ConnectingView(connection: connection, wordmark: wordmark) }
}

/// `content` presented as a real sheet over the bone field, as a page presents a popover, so its detent and whitespace show.
struct PresentedHost<Content: View>: View {
    @ViewBuilder let content: () -> Content
    @State private var shown = false

    var body: some View {
        Color.bone.ignoresSafeArea()
            .sheet(isPresented: $shown, content: content)
            .task { shown = true }
    }
}

/// The power button lit and off at the header's size, and the mark screen's tinted hero, on the field.
struct PowerButtonsHost: View {
    var body: some View {
        VStack(spacing: 40) {
            HStack(spacing: 40) {
                PowerButton(lit: true, label: "Power off dadi") {}
                PowerButton(lit: false, label: "Connect to dadi") {}
            }
            PowerButton(lit: false, label: "Connect to dadi", size: 112, tinted: true) {}
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(FieldBloom())
    }
}

/// Messages with links of every shape, as a thread draws them.
struct LinksHost: View {
    var body: some View {
        ScrollView {
            MessageText(blocks: MessageBlock.parse("A bare URL: https://cs.example.edu/101/schedule/week-11/graph-algorithms-quiz-practice and one with a trailing stop https://example.com/short.\n\nA titled [syllabus link](https://example.com/syllabus) inside a sentence that wraps over two lines so the favicon baseline shows.\n\nA link whose text is its URL: [https://www.example.org/a/b](https://www.example.org/a/b)\n\nAn autolink <https://example.net/x>, a mail link [write the professor](mailto:prof@example.edu), a relative [page](/relative), and code `https://code.example`.\n\n- A list item with [a link](https://swift.org/documentation)"))
                .padding(20)
        }
        .padding(.top, 80)
        .background(Color.bone.ignoresSafeArea())
    }
}

/// The status pill in each of its looks, one above the other: the live pill working and waiting, a finished block and a
/// failed one shut, and a finished block open.
struct ActivityPillsHost: View {
    /// A larger text size for the accessibility scene.
    var size: DynamicTypeSize = .large
    /// A narrower column, where the facts drop before the words cut.
    var width: CGFloat?
    var body: some View {
        VStack(spacing: 28) {
            StatusPill(kind: .working, label: "working") { EmptyView() }
            StatusPill(kind: .waiting, label: "waiting") { EmptyView() }
            StatusPill(kind: .worked, label: "Worked for 3m", quiet: " · 6 tool calls · 24k tokens", toggle: {}) { EmptyView() }
            StatusPill(kind: .failed, label: "Failed after 40s", quiet: " · 2 tool calls", toggle: {}) { EmptyView() }
            StatusPill(kind: .worked, label: "Worked for 3m", quiet: " · 6 tool calls · 24k tokens", open: true, toggle: {}) {
                Text("Reading the course page.").font(.footnote).foregroundStyle(.ink)
            }
        }
        .padding(.horizontal, 16)
        .frame(width: width)
        .dynamicTypeSize(size)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.bone.ignoresSafeArea())
    }
}

/// The thread's finished blocks open in place, as a tap leaves them (the harness cannot reach a pill inside its HoldCell):
/// the answer's block with thoughts inline and another agent's arrival, and the reminder-woken block with its marker.
struct WorkBlocksOpenHost: View {
    let services: Services

    var body: some View {
        StoreHost(services: services) { _ in
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(blocks) { block in
                        WorkBlockRow(agentId: "cs-101-specialist", block: block, open: true)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 60)
            }
            .background(Color.bone.ignoresSafeArea())
        }
    }

    private var blocks: [WorkBlock] {
        let items = [Fixtures.workBlock("work-7", from: 9, to: 8.5, activeSeconds: 30, toolCalls: 3, entries: Fixtures.workEntriesPast),
                     Fixtures.workBlock("work-8", from: 6, to: 5.5, activeSeconds: 20, toolCalls: 0, entries: Fixtures.workEntriesWoken)]
        return items.compactMap { item in
            (try? JSONSerialization.data(withJSONObject: item)).flatMap { try? ServiceJSON.verbatim.decode(WorkBlock.self, from: $0) }
        }
    }
}

/// Breadcrumb trails of every length, in a wide and a narrow frame, with the long one folded.
struct BreadcrumbsHost: View {
    var body: some View {
        let trail = ["Vault", "Development", "films-site", "infrastructure", "staging-cluster-with-a-very-long-name", "Item"]
        VStack(alignment: .leading, spacing: 24) {
            Breadcrumb(steps: [BreadcrumbStep(id: "a", label: "Vault", icon: "lock", action: {}), BreadcrumbStep(id: "b", label: "School")])
            Breadcrumb(steps: trail.enumerated().map { BreadcrumbStep(id: "\($0.offset)", label: $0.element, action: $0.offset == trail.count - 1 ? nil : {}) })
            Breadcrumb(steps: trail.enumerated().map { BreadcrumbStep(id: "\($0.offset)", label: $0.element, action: $0.offset == trail.count - 1 ? nil : {}) }).frame(width: 240)
            Breadcrumb(steps: trail.enumerated().map { BreadcrumbStep(id: "\($0.offset)", label: $0.element, action: $0.offset == trail.count - 1 ? nil : {}) }).frame(width: 150)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .padding(.top, 80)
        .background(Color.bone.ignoresSafeArea())
    }
}

/// The vault scoped to a nested folder, so its breadcrumb is on screen.
struct ChaaviScopedHost: View {
    let services: Services
    @State private var store: ChaaviStore?
    var body: some View {
        Group {
            if let store { NavigationStack { ChaaviPage(store: store, creating: .constant(false)) } }
        }
        .task {
            let made = ChaaviStore(chaavi: services.chaavi)
            made.scope = "Development/films-site/infra"
            store = made
            await made.load()
        }
    }
}

/// An item's sheet with its folder path above it, over a vault whose Face ID is stubbed; `revealed` opens it with the password
/// shown (a stub value) and `unlocked` holds the vault open first.
struct ChaaviItemHost: View {
    let services: Services
    var itemId = "i4"
    var unlocked = false
    var revealed = false
    @State private var store: ChaaviStore?
    var body: some View {
        Group {
            if let store, let item = store.items.first(where: { $0.id == itemId }) {
                ItemDetail(item: item, store: store, vault: store.vault, copy: { _ in }, reveals: revealed, toggleFavorite: {}, delete: {})
            }
        }
        .task {
            let made = ChaaviStore(chaavi: services.chaavi, vault: VaultLock(confirm: {}))
            await made.load()
            if unlocked { try? await made.vault.unlock() }
            store = made
        }
    }
}

/// What a Someday scene does once the list has loaded.
enum SomedayAction {
    /// Nothing: the list as it opens.
    case none
    /// The first task is asked to be scheduled tomorrow, through the fixture transport.
    case ask
    /// The first task is ticked, still on its strike.
    case tick
}

/// The Someday sheet's content on its own full-height surface, doing `action` once it has loaded.
struct SomedayHost: View {
    let services: Services
    var online = true
    var action = SomedayAction.none
    var body: some View {
        StoreHost(services: services) { stores in
            SomedayFrame(store: stores.planner, asks: stores.somedayAsks, online: online, action: action)
        }
    }
}

private struct SomedayFrame: View {
    let online: Bool
    let asks: SomedayAsks
    let action: SomedayAction
    @State private var actions: PlannerActions
    @State private var model = SomedayModel()

    init(store: PlannerStore, asks: SomedayAsks, online: Bool, action: SomedayAction) {
        self.online = online
        self.asks = asks
        self.action = action
        _actions = State(initialValue: PlannerActions(store: store, undo: UndoLedger(), message: { _, _ in }, reachable: { _ in true }, nameOf: { $0 }))
    }

    var body: some View {
        SomedaySheet(actions: actions, online: online, model: model)
            .padding(.top, 60)
            .background { FieldBloom().environment(\.holdsStill, true) }
            .task {
                try? await Task.sleep(for: .seconds(3))
                guard let task = model.tasks.first(where: { $0.id == "passport" }) else { return }
                switch action {
                case .none: break
                case .ask:
                    let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: .now))!
                    await asks.ask(task: task.id, title: task.title, agentId: task.owner, agentName: task.owner, day: tomorrow)
                case .tick: actions.ticker.tick(id: task.id, title: task.title, done: true)
                }
            }
    }
}

/// A thread open with its composer, through a node interruption and replacement: Home is never rebuilt, so the thread, the
/// draft and the composer stay, and the stores reload through the new transport once the connection is back.
struct RestoreHost: View {
    let services: Services
    @State private var presentation = ReconnectPresentation.none
    @State private var drafts: ThreadDrafts = {
        let drafts = ThreadDrafts()
        drafts.draft(for: "cs-101-specialist").text = "A draft that must survive the reconnect"
        return drafts
    }()

    var body: some View {
        ShellHost(services: services, page: .thread("cs-101-specialist"), online: presentation == .none, drafts: drafts)
            .reconnecting(presentation, reconnect: {})
            .task {
                try? await Task.sleep(for: .seconds(4))
                presentation = .pulse
                let config = URLSessionConfiguration.ephemeral
                config.protocolClasses = [StubProtocol.self]
                services.transport.replace(with: URLSession(configuration: config))
                try? await Task.sleep(for: .seconds(2))
                presentation = .line
                try? await Task.sleep(for: .seconds(3))
                presentation = .none
            }
    }
}

/// FixtureShell takes the app's window for the fixture shell when a debug build is launched with `-fixture` (the app's
/// FixtureLaunch finds it by name): Home over the stubbed services on a thread or on the Agents list, for the phone bench.
/// `thread:<mode>` opens the thread with Hath answering in that mode (`longdone`: a long thread whose last item is a
/// Worked-for pill); `phases:<mode>:<seconds>=<mode>,…` opens it in a mode and moves Hath through the others (PillPhasesHost),
/// so the live pill's changes can be recorded. Where the thread rests is read by the app's own LandingLog (`-landingLog`).
@objc(FixtureShell) final class FixtureShell: NSObject {
    @objc static func mount(_ page: String) {
        MainActor.assumeIsolated {
            guard let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.windows.first }).first else { return }
            AppOrientation.allow(.allButUpsideDown)
            let parts = page.split(separator: ":").map(String.init)
            if parts.count > 1 { HarnessState.hathOverride = parts[1] }
            let services = Services(session: PreviewHarness().session())
            PtyLink.scripted = ScriptedShell.dial
            let shell: AnyView
            if parts.first == "phases", parts.count > 2 {
                let phases = parts[2].split(separator: ",").compactMap { phase -> (after: Double, hath: String)? in
                    let pair = phase.split(separator: "=").map(String.init)
                    return pair.count == 2 ? Double(pair[0]).map { ($0, pair[1]) } : nil
                }
                shell = AnyView(PillPhasesHost(services: services, start: parts[1], phases: phases))
            } else if parts.first == "files" {
                // `-fixture files` is the file popover on the stubbed home's Documents; `-fixture files:<name>` on one file of it.
                HarnessState.hathOverride = nil
                let documents = "\(FileLink.home)/Documents"
                let link = parts.count > 1 ? FileLink(path: "\(documents)/\(parts[1])", folder: false) : FileLink(path: documents, folder: true)
                shell = AnyView(StoreHost(services: services) { _ in FileViewer(link: link) }.fieldGround())
            } else {
                shell = AnyView(ShellHost(services: services, page: parts.first == "thread" ? .thread("cs-101-specialist") : .dadi))
            }
            window.rootViewController = UIHostingController(rootView: AnyView(shell.environment(\.scenePhase, .active)))
        }
    }
}

/// Tab icons as the browser draws them: a full-colour mark, a near-black mark on a clear ground (which gets a light tile in dark
/// mode), and a tab with no icon (the letter tile). Each icon is a picture drawn here and handed to the favicon as Nas would.
struct WebIconsHost: View {
    private static func icon(_ color: UIColor, filled: Bool) -> Data {
        UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64)).pngData { context in
            if filled { UIColor.systemOrange.setFill(); context.fill(CGRect(x: 0, y: 0, width: 64, height: 64)) }
            color.setFill()
            context.cgContext.fillEllipse(in: CGRect(x: 14, y: 14, width: 36, height: 36))
        }
    }

    var body: some View {
        HStack(spacing: Spacing.x6) {
            WebFavicon(name: "Colour", size: 52, key: "icons-colour") { Self.icon(.systemTeal, filled: false) }
            WebFavicon(name: "GitHub", size: 52, key: "icons-dark") { Self.icon(UIColor(white: 0.05, alpha: 1), filled: false) }
            WebFavicon(name: "Filled", size: 52, key: "icons-filled") { Self.icon(UIColor(white: 0.05, alpha: 1), filled: true) }
            WebFavicon(name: "Unloaded", size: 52, loaded: false) { nil }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .fieldGround()
    }
}
