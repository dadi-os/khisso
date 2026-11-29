import SwiftUI

/// System in landscape, a dashboard of panes instead of one long column: the health with its rings and uptime in one row, the
/// services beside the drives, and under them, a scroll away, the devices on dadi, the helper tasks and the recent errors in three columns.
struct SystemLandscape: View {
    let store: SystemStore
    /// The section the drawer asked for; the page scrolls to it and clears it.
    @Binding var focus: SystemPage.Section?
    /// An agent's name from its id.
    let nameOf: (String) -> String
    /// False while dadi is out of reach, when a failed read is the connection's doing, not Nas's.
    let online: Bool
    /// The module whose errors the list is narrowed to.
    @Binding var errorsFrom: String?
    /// The errors to list, already narrowed.
    let errors: [NasLogGroup]
    /// Opens an error's log sheet.
    let openLog: (NasLogEntry) -> Void
    /// Puts a value on the clipboard.
    let copy: (String) -> Void

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.x3) {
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
                        overview(status).id(SystemPage.Section.overview)
                        HStack(spacing: Spacing.x3) {
                            services(status).id(SystemPage.Section.services)
                            drives(status).id(SystemPage.Section.drives).frame(width: 300)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    } else if store.problem == nil {
                        RoundedRectangle(cornerRadius: Radius.panel, style: .continuous).fill(Color.sageLine.opacity(0.28)).frame(height: 104)
                        SkeletonRows(count: 3, height: 48)
                    }
                    if !store.devices.isEmpty || !store.tasks.isEmpty || !store.errors.isEmpty {
                        HStack(alignment: .top, spacing: Spacing.x3) {
                            if !store.devices.isEmpty { devices.id(SystemPage.Section.devices) }
                            if !store.tasks.isEmpty { tasks.id(SystemPage.Section.tasks) }
                            if !store.errors.isEmpty { errorList.id(SystemPage.Section.errors) }
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, Spacing.x4)
                .padding(.vertical, Spacing.x2)
                .animation(Motion.settle, value: store.status)
            }
            .scrollIndicators(.hidden)
            .onChange(of: focus) {
                guard let focus else { return }
                withAnimation(Motion.settle) { reader.scrollTo(focus, anchor: .top) }
                self.focus = nil
            }
        }
        .denseDynamicType()
    }

    private func overview(_ status: NasStatus) -> some View {
        Pane {
            HStack(spacing: Spacing.x3) {
                HStack(spacing: Spacing.x2) {
                    Image(systemName: store.healthy ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                        .font(.title2)
                        .foregroundStyle(store.healthy ? Color.sageDeep : .danger)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(store.healthy ? "dadi is healthy" : "Something's down").font(.headline).foregroundStyle(.ink)
                        Text("Up \(SystemPage.uptime(status.uptimeSeconds))").font(.footnote).foregroundStyle(.inkMuted)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                SystemRing(title: "CPU", percent: status.cpu.usedPercent, diameter: 52)
                SystemRing(title: "Memory", percent: status.memory.usedPercent, diameter: 52)
                SystemRing(title: "Disk", percent: status.disk.usedPercent, diameter: 52)
            }
        }
    }

    private func services(_ status: NasStatus) -> some View {
        Pane(title: "Services", accessory: { Text("\(status.services.filter(\.healthy).count) of \(status.services.count) healthy").font(.caption).foregroundStyle(.inkMuted) }) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Spacing.x2), count: 2), spacing: Spacing.x2) {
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
    }

    private func drives(_ status: NasStatus) -> some View {
        Pane(title: "Drives") {
            VStack(spacing: Spacing.x3) {
                ForEach(status.disks, id: \.name) { DriveRow(disk: $0) }
            }
        }
    }

    private var devices: some View {
        Pane(title: "Devices on dadi") {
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
        }
    }

    private var tasks: some View {
        Pane(title: "Tasks", accessory: { Text("\(store.tasks.filter { $0.status == "working" }.count) working").font(.caption).foregroundStyle(.inkMuted) }) {
            VStack(spacing: 0) {
                ForEach(store.tasks) { task in
                    TaskRow(task: task, owner: nameOf(task.owner), showsOwner: true) { await store.load() }
                    if task.id != store.tasks.last?.id { Hairline() }
                }
            }
        }
    }

    private var errorList: some View {
        Pane(title: "Recent errors", accessory: {
            if let from = errorsFrom {
                Button { withAnimation(Motion.settle) { errorsFrom = nil } } label: {
                    Label("From \(from.capitalized)", systemImage: "xmark.circle.fill").font(.caption.weight(.semibold)).foregroundStyle(.sageText)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Show errors from every module")
            }
        }) {
            VStack(spacing: Spacing.x2) {
                if errors.isEmpty, let from = errorsFrom {
                    Text("No recent errors from \(from.capitalized).").font(.footnote).foregroundStyle(.inkMuted)
                }
                ForEach(errors) { group in
                    ErrorRow(group: group, open: openLog)
                        .contentShape(.contextMenuPreview, .rect(cornerRadius: Radius.card, style: .continuous))
                        .contextMenu {
                            Button { copy(group.entry.raw) } label: { Label("Copy line", systemImage: "doc.on.doc") }
                        }
                }
            }
        }
    }
}
