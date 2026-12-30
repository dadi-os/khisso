import SwiftUI

/// AgentTool is one browser or terminal an agent holds, as its thread's live pill shows it (Thaali's `agentTools`): a helper
/// task of its own that is at work (working, asking its agent, or held by the owner) or idle. An asleep or stopped task is
/// simply gone. It reads Nas's GET /tasks, which is what Khisso's helper rows and popovers read.
struct AgentTool: Identifiable, Equatable {
    let task: NasTask

    var id: String { task.task }
    var symbol: String { task.kind == "browser" ? "globe" : "terminal" }
    /// At work now; otherwise it is idle (open, with nothing running in it).
    var active: Bool { task.status != "idle" }
    /// Where it is, which is what tells one from another: a browser's page host, a terminal's name.
    var place: String { HelperRow.place(of: task) }

    /// Its state in words at `now`: "working", "idle · 23m", "paused", or "waiting on its agent" when it asked.
    func state(now: Date) -> String {
        switch task.status {
        case "asking": "waiting on its agent"
        case "paused": "paused"
        case "idle": "idle · \(RelativeAge.span(max(0, now.timeIntervalSince(task.lastActivity))))"
        default: "working"
        }
    }

    /// The tools of `agent` among `tasks`, most recently active first.
    static func of(_ tasks: [NasTask], agent: String) -> [AgentTool] {
        tasks.filter { $0.owner == agent && ["working", "asking", "paused", "idle"].contains($0.status) }
            .sorted { ($0.lastActivity, $0.task) > ($1.lastActivity, $1.task) }
            .map(AgentTool.init)
    }

    /// The most icons a pill's face stacks before the rest are a "+N".
    static let cap = 4

    /// What a face shows of `tools`: the first `cap`, and how many more there are. One past the cap is shown whole, since
    /// a "+1" would take the room of the icon it stands for.
    static func stack(_ tools: [AgentTool], cap: Int = cap) -> (shown: [AgentTool], more: Int) {
        let count = tools.count == cap + 1 ? cap + 1 : min(tools.count, cap)
        return (Array(tools.prefix(count)), tools.count - count)
    }

    /// What a list of `tools` is called: "Tabs and terminals", or "Tabs" or "Terminals" when it holds one kind.
    static func title(_ tools: [AgentTool]) -> String {
        let browsers = tools.contains { $0.task.kind == "browser" }, terminals = tools.contains { $0.task.kind != "browser" }
        return browsers && terminals ? "Tabs and terminals" : browsers ? "Tabs" : "Terminals"
    }

    /// A count of `tools` in words, for VoiceOver: "3 tabs and terminals".
    static func spoken(_ tools: [AgentTool]) -> String {
        "\(tools.count) \(tools.count == 1 ? (tools[0].task.kind == "browser" ? "tab" : "terminal") : title(tools).lowercased())"
    }
}

/// ToolStack is an agent's browsers and terminals on its status pill's face (Thaali's ToolStack, for a phone): bare caption-size
/// icons in a row, the most recently active first, one at work in full ink and an idle one faint; past the cap the rest
/// are a quiet "+N". No chip, fill or badge. Thaali tucks each icon behind the last and spreads the pile under the pointer;
/// a phone has no pointer and the slivers read as stray marks at this size, so here each icon is whole, and they only
/// tell: the face is one button that opens the pill, whose card lists them all, each row opening its own (ToolList).
struct ToolStack: View {
    let tools: [AgentTool]

    var body: some View {
        let (shown, more) = AgentTool.stack(tools)
        HStack(spacing: Spacing.x1) {
            ForEach(shown) { tool in
                Image(systemName: tool.symbol)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(tool.active ? Color.ink : .inkFaint)
                    .transition(.opacity)
            }
            if more > 0 {
                Text("+\(more)").font(.caption2.weight(.medium)).monospacedDigit().foregroundStyle(.inkMuted)
            }
        }
        .dadiAnimation(Motion.snap, value: shown.map(\.id))
        .accessibilityHidden(true)
    }
}

/// ToolList is the section of an open live pill that lists the agent's browsers and terminals (Thaali's "Tabs and
/// terminals"), in the stack's order: a quiet label with the count at its right, then a row each, its icon (faint when
/// idle), where it is, and its state at the row's end. A row opens its popover (TaskSheet), with the live page or
/// terminal in it; holding it gives Open and, for a browser, Copy address. Four rows, then "Show N more" in place. When
/// the tasks could not be read it says so in place of the rows it cannot vouch for.
struct ToolList: View {
    let tools: [AgentTool]
    /// The owning agent's name.
    let owner: String
    /// Why the tasks could not be read, when they could not.
    var problem: String?
    /// Reads the tasks again, after the owner changed one in its popover.
    let changed: () async -> Void

    @State private var all = false
    /// The rows shown before "Show N more".
    static let rows = 4

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !tools.isEmpty {
                HStack(alignment: .firstTextBaseline) {
                    Text(AgentTool.title(tools))
                    Spacer(minLength: 0)
                    Text("\(tools.count)").monospacedDigit()
                }
                .font(.caption)
                .foregroundStyle(.inkFaint)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(AgentTool.spoken(tools))
                ForEach(all ? tools : Array(tools.prefix(Self.rows))) { tool in
                    ToolRow(tool: tool, owner: owner, changed: changed)
                }
                if !all && tools.count > Self.rows {
                    Button("Show \(tools.count - Self.rows) more") { all = true }
                        .buttonStyle(.plain)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color.sageDeep)
                        .frame(minHeight: 44)
                }
            }
            if let problem {
                ProblemLabel("Tabs and terminals could not be read: \(problem)")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// One tool's row in a ToolList.
private struct ToolRow: View {
    let tool: AgentTool
    let owner: String
    let changed: () async -> Void

    @State private var acting = false

    var body: some View {
        let browser = tool.task.kind == "browser"
        HoldCell(action: { acting = true }, corner: Radius.chip, menu: [
            [HoldItem(title: browser ? "Open browser" : "Open terminal", symbol: "rectangle.portrait.and.arrow.forward") { acting = true }],
            tool.task.activeUrl.map { address in [HoldItem(title: "Copy address", symbol: "link") { UIPasteboard.general.string = address; Health.shared.say("Copied") }] } ?? [],
        ]) {
            TimelineView(.everyMinute) { context in
                let state = tool.state(now: context.date)
                HStack(alignment: .firstTextBaseline, spacing: Spacing.x2) {
                    Image(systemName: tool.symbol).font(.caption.weight(.medium)).foregroundStyle(tool.active ? Color.ink : .inkFaint)
                    Text(tool.place).foregroundStyle(.ink).lineLimit(1).truncationMode(.middle).layoutPriority(1)
                    Spacer(minLength: Spacing.x1)
                    Text(state).foregroundStyle(.inkMuted).lineLimit(1).fixedSize()
                }
                .font(.footnote)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(.rect)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(browser ? "Open browser" : "Open terminal"): \(tool.place), \(RelativeAge.spoken(state))")
                .accessibilityAddTraits(.isButton)
            }
        }
        .taskSheet(isPresented: $acting, task: tool.task, owner: owner, changed: changed)
    }
}
