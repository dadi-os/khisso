import SwiftUI

/// System: the box at a glance. Rings for its processor, memory and disk, how
/// long it has been up, each module's health, every device on dadi but the
/// box, every browser and terminal helper task (tapping one opens its card), and the latest errors in the logs. The meters and devices refresh
/// every two seconds while open, as in thaali; the slower log read keeps its
/// own pace so it never holds them up. The bar's menu jumps to a section; holding
/// a module shows its errors or copies its status, holding a device copies
/// its address, and holding an error copies its line.
struct SystemPage: View {
    /// The page's sections, which the bar's menu jumps to.
    enum Section: String, CaseIterable, Hashable {
        case overview = "Overview"
        case services = "Services"
        case drives = "Drives"
        case tasks = "Tasks"
        case devices = "Devices on dadi"
        case errors = "Recent errors"
    }

    let store: SystemStore
    /// The section the bar's menu asked for; the page scrolls to it and clears it.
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
        list
        .refreshable { await store.load() }
        .sensoryFeedback(.done, trigger: copies)
        .sheet(item: Binding(get: { opened.map(LogSheetItem.init) }, set: { opened = $0?.entry })) { item in
            LogDetail(entry: item.entry)
                .presentationDetents([.medium, .large])
        }
        .navigationTitle("System")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { SystemMenu(store: store) { focus = $0 } }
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

    /// Every section in one inset grouped list, in both orientations, as Settings lays out a device.
    private var list: some View {
        ScrollViewReader { reader in
            List {
                if store.status != nil, let problem = store.problem {
                    SwiftUI.Section {
                        if online {
                            ModuleBanner(module: "nas", why: problem)
                        } else if let since = store.lastRead {
                            StaleBanner(since: since)
                        }
                    }
                }
                if let status = store.status {
                    SwiftUI.Section {
                        SystemOverview(status: status, healthy: store.healthy)
                    } header: {
                        heading(.overview)
                    }
                    SwiftUI.Section {
                        ForEach(status.services, id: \.name) { service in
                            ServiceRow(service: service)
                                .contextMenu {
                                    Button {
                                        withAnimation(Motion.settle) { errorsFrom = service.name }
                                        focus = .errors
                                    } label: { Label("Show its errors", systemImage: "exclamationmark.bubble") }
                                    Button { copy("\(service.name.capitalized): \(service.healthy ? "healthy" : "down")") } label: { Label("Copy status", systemImage: "doc.on.doc") }
                                }
                        }
                    } header: {
                        heading(.services)
                    }
                    SwiftUI.Section {
                        ForEach(status.disks, id: \.name) { DriveRow(disk: $0) }
                    } header: {
                        heading(.drives)
                    }
                } else if store.problem == nil {
                    SwiftUI.Section { SkeletonRows(count: 4, height: 44) }
                }
                if !store.tasks.isEmpty {
                    SwiftUI.Section {
                        ForEach(store.tasks) { task in
                            HelperRow(task: task, owner: nameOf(task.owner), showsOwner: true) { await store.load() }
                        }
                    } header: {
                        heading(.tasks, detail: "\(store.tasks.filter { $0.status == "working" }.count) working")
                    }
                }
                if !store.devices.isEmpty {
                    SwiftUI.Section {
                        ForEach(store.devices) { device in
                            DeviceRow(device: device)
                                .contextMenu {
                                    if let address = device.ipAddresses.first {
                                        Button { copy(address) } label: { Label("Copy address", systemImage: "doc.on.doc") }
                                    }
                                    Button { copy(device.nodeName) } label: { Label("Copy name", systemImage: "textformat") }
                                }
                        }
                    } header: {
                        heading(.devices)
                    }
                }
                if !store.errors.isEmpty {
                    SwiftUI.Section {
                        if let errorsFrom, shownErrors.isEmpty {
                            Text("No recent errors from \(errorsFrom.capitalized).").foregroundStyle(.secondary)
                        }
                        ForEach(shownErrors) { group in
                            ErrorRow(group: group) { opened = $0 }
                                .contextMenu {
                                    Button { copy(group.entry.raw) } label: { Label("Copy line", systemImage: "doc.on.doc") }
                                }
                        }
                    } header: {
                        HStack {
                            heading(.errors, detail: errorsFrom.map { "from \($0.capitalized)" })
                            if errorsFrom != nil {
                                Button("Show all") { withAnimation(Motion.settle) { errorsFrom = nil } }
                                    .font(.subheadline)
                                    .textCase(nil)
                                    .accessibilityLabel("Show errors from every module")
                            }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .overlay {
                if let problem = store.problem, store.status == nil {
                    ErrorCard(service: "nas", status: store.problemStatus, message: problem) { Task { await store.load() } }
                }
            }
            .animation(Motion.settle, value: store.status)
            .animation(Motion.settle, value: errorsFrom)
            .onChange(of: focus) {
                guard let focus else { return }
                withAnimation(Motion.settle) { reader.scrollTo(focus, anchor: .top) }
                self.focus = nil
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

    /// A section's header, which the jump menu scrolls to, with what it holds when that is worth saying.
    private func heading(_ section: Section, detail: String? = nil) -> some View {
        HStack {
            Text(section.rawValue)
            Spacer()
            if let detail { Text(detail).textCase(nil) }
        }
        .id(section)
    }

    /// Puts `value` on this device's clipboard.
    private func copy(_ value: String) {
        UIPasteboard.general.string = value
        copies += 1
    }
}
