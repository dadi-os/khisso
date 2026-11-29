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
    @Environment(\.landscape) private var landscape

    private let refresh: Duration = .seconds(2)
    private let logRefresh: Duration = .seconds(10)

    var body: some View {
        Group {
            if landscape {
                SystemLandscape(store: store, focus: $focus, nameOf: nameOf, online: online, errorsFrom: $errorsFrom, errors: shownErrors, openLog: { opened = $0 }, copy: copy(_:))
            } else {
                portrait
            }
        }
        .refreshable { await store.load() }
        .sensoryFeedback(.done, trigger: copies)
        .sheet(item: Binding(get: { opened.map(LogSheetItem.init) }, set: { opened = $0?.entry })) { item in
            LogDetail(entry: item.entry)
                .presentationDetents([.medium, .large])
                .presentationBackground(Color.boneRaised)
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

    /// The page in portrait: every section in one scroll.
    private var portrait: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.x5) {
                    if store.status != nil, let problem = store.problem {
                        if online {
                            ModuleBanner(module: "nas", why: problem)
                        } else if let since = store.lastRead {
                            StaleBanner(since: since)
                        }
                    }
                    if let problem = store.problem, store.status == nil {
                        ErrorCard(service: "nas", status: store.problemStatus, message: problem) { Task { await store.load() } }
                    }
                    if let status = store.status {
                        SystemOverview(status: status, healthy: store.healthy)
                            .id(Section.overview)
                        section(.services) {
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: Spacing.x2)], spacing: Spacing.x2) {
                                ForEach(status.services, id: \.name) { service in
                                    ServiceCard(service: service)
                                        .contentShape(.contextMenuPreview, .rect(cornerRadius: Radius.card, style: .continuous))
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
                                    DriveRow(disk: disk)
                                        .padding(Spacing.x3)
                                        .background(.boneRaised.opacity(0.7), in: .rect(cornerRadius: Radius.card, style: .continuous))
                                }
                            }
                        }
                    } else if store.problem == nil {
                        RoundedRectangle(cornerRadius: 28, style: .continuous).fill(Color.sageLine.opacity(0.28)).frame(height: 190)
                        section(.services) { SkeletonRows(count: 3, height: 48) }
                        section(.drives) { SkeletonRows(count: 2, height: 82) }
                    }
                    if !store.tasks.isEmpty {
                        section(.tasks, detail: "\(store.tasks.filter { $0.status == "working" }.count) working") {
                            VStack(spacing: 0) {
                                ForEach(store.tasks) { task in
                                    TaskRow(task: task, owner: nameOf(task.owner), showsOwner: true) { await store.load() }
                                    if task.id != store.tasks.last?.id { Hairline() }
                                }
                            }
                            .padding(.horizontal, Spacing.x3)
                            .background(.boneRaised.opacity(0.7), in: .rect(cornerRadius: Radius.card, style: .continuous))
                        }
                    }
                    if !store.devices.isEmpty {
                        section(.devices) {
                            VStack(spacing: 0) {
                                ForEach(store.devices) { device in
                                    DeviceRow(device: device)
                                        .contentShape(.contextMenuPreview, .rect(cornerRadius: Radius.card, style: .continuous))
                                        .contextMenu {
                                            if let address = device.ipAddresses.first {
                                                Button { copy(address) } label: { Label("Copy address", systemImage: "doc.on.doc") }
                                            }
                                            Button { copy(device.nodeName) } label: { Label("Copy name", systemImage: "textformat") }
                                        }
                                    if device.id != store.devices.last?.id { Hairline() }
                                }
                            }
                            .padding(.horizontal, Spacing.x3)
                            .background(.boneRaised.opacity(0.7), in: .rect(cornerRadius: Radius.card, style: .continuous))
                        }
                    }
                    if !store.errors.isEmpty {
                        section(.errors) {
                            VStack(spacing: Spacing.x2) {
                                if let errorsFrom {
                                    Button { withAnimation(Motion.settle) { self.errorsFrom = nil } } label: {
                                        Label("From \(errorsFrom.capitalized)", systemImage: "xmark.circle.fill")
                                            .font(.footnote.weight(.semibold))
                                            .foregroundStyle(.sageText)
                                            .padding(.horizontal, Spacing.x3)
                                            .padding(.vertical, Spacing.x1)
                                            .background(.sage.opacity(0.16), in: .capsule)
                                    }
                                    .buttonStyle(.plain)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .accessibilityLabel("Show errors from every module")
                                    if shownErrors.isEmpty {
                                        Text("No recent errors from \(errorsFrom.capitalized).")
                                            .font(.footnote)
                                            .foregroundStyle(.inkMuted)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                    }
                                }
                                ForEach(shownErrors) { group in
                                    ErrorRow(group: group) { opened = $0 }
                                        .contentShape(.contextMenuPreview, .rect(cornerRadius: Radius.card, style: .continuous))
                                        .contextMenu {
                                            Button { copy(group.entry.raw) } label: { Label("Copy line", systemImage: "doc.on.doc") }
                                        }
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, Spacing.x5)
                .padding(.bottom, 40)
                .frame(maxWidth: 820)
                .frame(maxWidth: .infinity)
                .containerRelativeFrame(.horizontal)
                .animation(Motion.settle, value: store.status)
                .animation(Motion.settle, value: errorsFrom)
            }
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

    private func section<Content: View>(_ section: Section, detail: String? = nil, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Spacing.x2) {
            HStack {
                Text(section.rawValue.uppercased())
                    .font(.caption2.weight(.semibold))
                    .tracking(1.4)
                    .foregroundStyle(.inkFaint)
                Spacer()
                if let detail { Text(detail).font(.caption).foregroundStyle(.inkMuted) }
            }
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
