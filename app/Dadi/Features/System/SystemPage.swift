import SwiftUI

/// System: the box at a glance, as the page was before it became a grouped list. The health and uptime over the processor,
/// memory and disk rings on one card, then each module's health as a two-column grid of tiles, every drive with its used bar,
/// every browser and terminal helper task (HelperRow; tapping one opens its popover; asleep ones are never listed), every
/// device on dadi but the box (online first) and the latest errors in the logs, each under a small-caps label on the field.
/// The title is pinned at the top left as on Agents, with the green glass power button (PowerButton) at the right: it powers dadi off on this device
/// (the node stops, remembered across launches) and the app returns to the mark, which powers it on. The meters and devices refresh every two
/// seconds while open, as in thaali; the slower log read keeps its own pace. Holding a module shows its errors or copies its
/// status, holding a device copies its address or name, and holding an error copies its line.
struct SystemPage: View {
    /// The page's sections, which the page scrolls to (a module's Show its errors scrolls to the errors).
    enum Section: String, CaseIterable, Hashable {
        case overview = "Overview"
        case services = "Modules"
        case drives = "Drives"
        case tasks = "Helpers"
        case devices = "Devices"
        case errors = "Errors"
    }

    let store: SystemStore
    /// The section to scroll to; the page scrolls to it and clears it.
    @Binding var focus: Section?
    /// An agent's name from its id.
    let nameOf: (String) -> String
    /// False while dadi is out of reach, when a failed read is the connection's doing, not Nas's.
    let online: Bool
    /// Opens the Browser page; nil where there is none (a preview).
    var openBrowser: (() -> Void)?
    /// What the Browser row says under its name, such as the pinned count; nil says nothing.
    var browserSummary: String?

    /// This device's connection, which the power button turns off; absent in previews.
    @Environment(Connection.self) private var connection: Connection?
    @State private var opened: NasLogEntry?
    /// The module whose errors the list is narrowed to.
    @State private var errorsFrom: String?
    @State private var copies = 0

    private let refresh: Duration = .seconds(2)
    private let logRefresh: Duration = .seconds(10)

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.x2) {
                    problems
                    if let openBrowser { browserRow(openBrowser) }
                    if let status = store.status {
                        SystemOverview(status: status, healthy: store.healthy).id(Section.overview)
                        section(.services, summary: Self.modules(status)) {
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: Spacing.x2)], spacing: Spacing.x2) {
                                let erring = Set(NasLogGroup.grouped(store.errors).map(\.entry.service))
                                ForEach(status.services, id: \.name) { service in
                                    PopoverCard(flush: true) { HoldCell(corner: ServiceTile.corner, menu: [
                                        erring.contains(service.name) ? [HoldItem(title: "Show its errors", symbol: "exclamationmark.bubble") {
                                            withAnimation(Motion.settle) { errorsFrom = service.name }
                                            focus = .errors
                                        }] : [],
                                        [HoldItem(title: "Copy status", symbol: "doc.on.doc") { copy("\(service.name.capitalized): \(service.healthy ? "healthy" : "down")") }],
                                    ]) {
                                        ServiceTile(service: service)
                                    } }
                                }
                            }
                        }
                        section(.drives, summary: "\(status.disks.count)") {
                            VStack(spacing: Spacing.x2) {
                                ForEach(status.disks, id: \.name) { disk in
                                    PopoverCard { DriveRow(disk: disk).padding(.vertical, Spacing.x4) }
                                }
                            }
                        }
                    } else if store.problem == nil {
                        SkeletonRows(count: 4, height: 64)
                    }
                    ListedSection(title: Section.tasks.rawValue, items: HelperRow.listed(store.tasks), summary: HelperRow.summary(store.tasks)) { tasks in
                        rows(tasks) { task in
                            HelperRow(task: task, owner: nameOf(task.owner), showsOwner: true) { await store.load() }
                                .padding(.horizontal, Spacing.x4)
                        }
                    }
                    .id(Section.tasks)
                    ListedSection(title: Section.devices.rawValue, items: store.devices, summary: "\(store.devices.filter(\.online).count) online") { devices in
                        rows(devices) { device in
                            HoldCell(corner: Radius.control, menu: [
                                device.ipAddresses.first.map { address in [HoldItem(title: "Copy address", symbol: "doc.on.doc") { copy(address) }] } ?? [],
                                [HoldItem(title: "Copy name", symbol: "textformat") { copy(device.nodeName) }],
                            ]) {
                                DeviceRow(device: device).padding(.vertical, Spacing.x3).padding(.horizontal, Spacing.x4)
                            }
                        }
                    }
                    .id(Section.devices)
                    errors
                }
                .padding(.horizontal, Spacing.x5)
                .padding(.top, Spacing.x2)
                .padding(.bottom, Spacing.x8)
                .frame(maxWidth: 820)
                .frame(maxWidth: .infinity)
                .animation(Motion.settle, value: store.status)
                .animation(Motion.settle, value: errorsFrom)
            }
            .onChange(of: focus) {
                guard let focus else { return }
                withAnimation(Motion.settle) { reader.scrollTo(focus, anchor: .top) }
                self.focus = nil
            }
        }
        .overlay {
            if let problem = store.problem, store.status == nil {
                ErrorCard(service: "nas", status: store.problemStatus, message: problem) { Task { await store.load() } }
            }
        }
        .refreshable { await store.load() }
        .onChange(of: shownErrors.isEmpty) { _, none in if none && errorsFrom != nil { errorsFrom = nil } }
        .sensoryFeedback(.done, trigger: copies)
        .sheet(item: Binding(get: { opened.map(LogSheetItem.init) }, set: { opened = $0?.entry })) { item in
            LogDetail(entry: item.entry)
                .presentationDetents([.medium, .large])
        }
        .pinnedLeadingTitle("System")
        .toolbar {
            if let connection {
                ToolbarItem(placement: .topBarTrailing) {
                    PowerButton(lit: connection.state == .connected, label: "Power off dadi") { connection.powerOff() }
                        .accessibilityIdentifier("system-power")
                }
                .sharedBackgroundVisibility(.hidden)
            }
        }
        .task(id: store.changes) { await store.load() }
        .task {
            while !Task.isCancelled {
                await store.load()
                do { try await Task.sleep(for: refresh) } catch { return }
            }
        }
        .task {
            while !Task.isCancelled {
                await store.loadErrors()
                do { try await Task.sleep(for: logRefresh) } catch { return }
            }
        }
    }

    /// The Browser row: one tap opens the page of spaces, pinned tabs and favorites.
    private func browserRow(_ open: @escaping () -> Void) -> some View {
        PopoverCard(flush: true) {
            Button(action: open) {
                HStack(spacing: Spacing.x3) {
                    Image(systemName: "globe").font(.body.weight(.medium)).foregroundStyle(Color.sageDeep).frame(width: 30)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Browser").font(.subheadline.weight(.semibold)).foregroundStyle(Color.ink)
                        if let browserSummary { Text(browserSummary).font(.subtext).foregroundStyle(Color.inkMuted).lineLimit(1) }
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.tertiary)
                }
                .padding(.vertical, Spacing.x3)
                .padding(.horizontal, Spacing.x4)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("system-browser")
        }
    }

    /// Why the page may be out of date: Nas failing while dadi is reachable, or dadi out of reach since the last read.
    @ViewBuilder
    private var problems: some View {
        if store.status != nil, let problem = store.problem {
            if online {
                ModuleBanner(module: "nas", why: problem)
            } else if let since = store.lastRead {
                StaleBanner(since: since)
            }
        }
    }

    /// The latest errors, every module's or the chosen one's, on one card; Show all clears the choice. With none, no section.
    private var errors: some View {
        ListedSection(title: Section.errors.rawValue, items: shownErrors, summary: "\(shownErrors.count)") {
            if errorsFrom != nil {
                Button("Show all") { withAnimation(Motion.settle) { errorsFrom = nil } }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.sageDeep)
                    .accessibilityLabel("Show errors from every module")
            }
        } rows: { groups in
            rows(groups) { group in
                HoldCell(corner: Radius.control, menu: [[HoldItem(title: "Copy line", symbol: "doc.on.doc") { copy(group.entry.raw) }]]) {
                    ErrorRow(group: group) { opened = $0 }.padding(.vertical, Spacing.x3).padding(.horizontal, Spacing.x4)
                }
            }
        }
        .id(Section.errors)
    }

    /// `items` as rows of one flush near-white card, each reaching its sides (a held row lifts as the card's full width), a
    /// hairline between each at the words' inset.
    private func rows<Item: Identifiable, Row: View>(_ items: [Item], @ViewBuilder row: @escaping (Item) -> Row) -> some View {
        PopoverCard(flush: true) {
            VStack(spacing: 0) {
                ForEach(items) { item in
                    row(item)
                    if item.id != items.last?.id { Hairline().padding(.horizontal, Spacing.x4) }
                }
            }
        }
    }

    /// The errors to list: every module's, or the chosen module's.
    private var shownErrors: [NasLogGroup] {
        let groups = NasLogGroup.grouped(store.errors)
        guard let errorsFrom else { return groups }
        return groups.filter { $0.entry.service == errorsFrom }
    }

    /// How long the box has been up: "11 days, 4 hours".
    static func uptime(_ seconds: Int) -> String {
        Duration.seconds(seconds).formatted(.units(allowed: [.days, .hours, .minutes], width: .wide, maximumUnitCount: 2))
    }

    /// A section that always shows (the modules and drives of a box that answered): the shared SectionHeader with its
    /// one-phrase summary, then its content.
    private func section<Content: View>(_ section: Section, summary: String?, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionHeader(title: section.rawValue, count: summary)
            content()
        }
        .id(section)
    }

    /// The modules' health in a phrase: All healthy, or how many are down.
    static func modules(_ status: NasStatus) -> String {
        let down = status.services.filter { !$0.healthy }.count
        return down == 0 ? "All healthy" : "\(down) down"
    }

    /// Puts `value` on this device's clipboard.
    private func copy(_ value: String) {
        UIPasteboard.general.string = value
        copies += 1
    }
}
