import SwiftUI

/// System: the box at a glance, as the page was before it became a grouped list. The health and uptime over the processor,
/// memory and disk rings on one card, then each module's health as a two-column grid of tiles, every drive with its used bar,
/// every browser and terminal helper task (HelperRow; tapping one opens its popover; asleep ones are never listed), every
/// device on dadi but the box (online first) and the latest errors in the logs, each under a small-caps label on the field.
/// The title is pinned at the top left as on Agents, with nothing at the right. The meters and devices refresh every two
/// seconds while open, as in thaali; the slower log read keeps its own pace. Holding a module shows its errors or copies its
/// status, holding a device copies its address or name, and holding an error copies its line.
struct SystemPage: View {
    /// The page's sections, which the page scrolls to (a module's Show its errors scrolls to the errors).
    enum Section: String, CaseIterable, Hashable {
        case overview = "Overview"
        case services = "Services"
        case drives = "Drives"
        case tasks = "Helper tasks"
        case devices = "Devices on dadi"
        case errors = "Recent errors"
    }

    let store: SystemStore
    /// The section to scroll to; the page scrolls to it and clears it.
    @Binding var focus: Section?
    /// An agent's name from its id.
    let nameOf: (String) -> String
    /// False while dadi is out of reach, when a failed read is the connection's doing, not Nas's.
    let online: Bool

    @State private var opened: NasLogEntry?
    /// The module whose errors the list is narrowed to.
    @State private var errorsFrom: String?
    @State private var copies = 0

    private let refresh: Duration = .seconds(2)
    private let logRefresh: Duration = .seconds(10)

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.x6) {
                    problems
                    if let status = store.status {
                        SystemOverview(status: status, healthy: store.healthy).id(Section.overview)
                        section(.services) {
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: Spacing.x2)], spacing: Spacing.x2) {
                                ForEach(status.services, id: \.name) { service in
                                    ServiceTile(service: service)
                                        .contextMenu {
                                            Button {
                                                withAnimation(Motion.settle) { errorsFrom = service.name }
                                                focus = .errors
                                            } label: { Label("Show its errors", systemImage: "exclamationmark.bubble") }
                                            Button { copy("\(service.name.capitalized): \(service.healthy ? "healthy" : "down")") } label: { Label("Copy status", systemImage: "doc.on.doc") }
                                        }
                                }
                            }
                        }
                        section(.drives) {
                            VStack(spacing: Spacing.x2) {
                                ForEach(status.disks, id: \.name) { disk in
                                    PopoverCard { DriveRow(disk: disk).padding(.vertical, Spacing.x4) }
                                }
                            }
                        }
                    } else if store.problem == nil {
                        SkeletonRows(count: 4, height: 64)
                    }
                    if !store.tasks.isEmpty {
                        section(.tasks, detail: "\(store.tasks.filter { $0.status == "working" }.count) working") {
                            rows(store.tasks) { task in
                                HelperRow(task: task, owner: nameOf(task.owner), showsOwner: true) { await store.load() }
                            }
                        }
                    }
                    if !store.devices.isEmpty {
                        section(.devices) {
                            rows(store.devices) { device in
                                DeviceRow(device: device)
                                    .padding(.vertical, Spacing.x3)
                                    .contextMenu {
                                        if let address = device.ipAddresses.first {
                                            Button { copy(address) } label: { Label("Copy address", systemImage: "doc.on.doc") }
                                        }
                                        Button { copy(device.nodeName) } label: { Label("Copy name", systemImage: "textformat") }
                                    }
                            }
                        }
                    }
                    if !store.errors.isEmpty { errors }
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
        .sensoryFeedback(.done, trigger: copies)
        .sheet(item: Binding(get: { opened.map(LogSheetItem.init) }, set: { opened = $0?.entry })) { item in
            LogDetail(entry: item.entry)
                .presentationDetents([.medium, .large])
        }
        .pinnedLeadingTitle("System")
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

    /// The latest errors, every module's or the chosen one's, on one card; Show all clears the choice.
    private var errors: some View {
        section(.errors, detail: errorsFrom.map { "from \($0.capitalized)" }, clear: errorsFrom == nil ? nil : { withAnimation(Motion.settle) { errorsFrom = nil } }) {
            if let errorsFrom, shownErrors.isEmpty {
                Text("No recent errors from \(errorsFrom.capitalized).").font(.footnote).foregroundStyle(.inkMuted)
            } else {
                rows(shownErrors) { group in
                    ErrorRow(group: group) { opened = $0 }
                        .padding(.vertical, Spacing.x3)
                        .contextMenu {
                            Button { copy(group.entry.raw) } label: { Label("Copy line", systemImage: "doc.on.doc") }
                        }
                }
            }
        }
    }

    /// `items` as rows of one near-white card, a hairline between each.
    private func rows<Item: Identifiable, Row: View>(_ items: [Item], @ViewBuilder row: @escaping (Item) -> Row) -> some View {
        PopoverCard {
            VStack(spacing: 0) {
                ForEach(items) { item in
                    row(item)
                    if item.id != items.last?.id { Hairline() }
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

    /// A section: its small-caps label on the field (with what it holds when that is worth saying, and Show all while it is
    /// narrowed), then its content.
    private func section<Content: View>(_ section: Section, detail: String? = nil, clear: (() -> Void)? = nil, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Spacing.x2) {
            HStack(alignment: .firstTextBaseline) {
                Text(section.rawValue.uppercased())
                    .font(.caption2.weight(.semibold))
                    .tracking(1.4)
                    .foregroundStyle(.inkFaint)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if let detail { Text(detail).font(.caption).foregroundStyle(.inkMuted) }
                if let clear {
                    Button("Show all", action: clear)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.sageDeep)
                        .accessibilityLabel("Show errors from every module")
                }
            }
            .padding(.horizontal, Spacing.x1)
            content()
        }
        .id(section)
    }

    /// Puts `value` on this device's clipboard.
    private func copy(_ value: String) {
        UIPasteboard.general.string = value
        copies += 1
    }
}
