import SwiftUI

/// System's jump menu in the navigation bar: the box's health as its heading, then the page's sections with what each holds
/// (how many modules are down, devices online, recent errors), each scrolling the page to it.
struct SystemMenu: View {
    let store: SystemStore
    /// Scrolls the page to a section.
    let choose: (SystemPage.Section) -> Void

    var body: some View {
        Menu {
            Section(heading) {
                ForEach(SystemPage.Section.allCases, id: \.self) { section in
                    Button { choose(section) } label: {
                        Label(section.rawValue, systemImage: symbol(section))
                        Text(detail(section))
                    }
                }
            }
        } label: {
            Label("Jump to section", systemImage: store.status == nil || store.healthy ? "list.bullet" : "exclamationmark.triangle.fill")
        }
    }

    /// The box's health in one line.
    private var heading: String {
        guard let status = store.status else { return store.problem ?? "Reading the box\u{2026}" }
        return "\(store.healthy ? "dadi is healthy" : "Something's down") · up \(SystemPage.uptime(status.uptimeSeconds))"
    }

    private func symbol(_ section: SystemPage.Section) -> String {
        switch section {
        case .overview: "gauge.with.dots.needle.50percent"
        case .services: "square.stack.3d.up"
        case .drives: "internaldrive"
        case .tasks: "rectangle.stack"
        case .devices: "iphone.gen3"
        case .errors: "exclamationmark.bubble"
        }
    }

    /// What a section holds, in a word or two.
    private func detail(_ section: SystemPage.Section) -> String {
        guard let status = store.status else { return "" }
        switch section {
        case .overview:
            return "CPU \(Int(status.cpu.usedPercent.rounded()))%"
        case .services:
            let down = status.services.filter { !$0.healthy }.count
            return down == 0 ? "All healthy" : "\(down) down"
        case .drives:
            return "\(Int(status.disk.usedPercent.rounded()))% used"
        case .tasks:
            let working = store.tasks.filter { $0.status == "working" }.count
            return store.tasks.isEmpty ? "None" : "\(working) working"
        case .devices:
            return "\(store.devices.filter(\.online).count) online"
        case .errors:
            return store.errors.isEmpty ? "None" : "\(store.errors.count)"
        }
    }
}
