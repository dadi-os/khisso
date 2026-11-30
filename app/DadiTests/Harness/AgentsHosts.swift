import SwiftUI
@testable import Khisso

/// The Agents tab inside Home over a roster with a chosen number of agents live in Now, as the phone shows it. `thoughts` are
/// applied to working agents as Hath's `agent_thought` events would be, after the roster has loaded; `reflowTo`, when set,
/// changes the roster to that many live agents a moment after the first shot, so the grid's spring can be photographed.
struct AgentsShellHost: View {
    let services: Services
    @State var page: HomeView.Page = .dadi
    var thoughts: [String: String] = [:]
    var reflowTo: Int?

    var body: some View {
        StoreHost(services: services) { stores, toaster in
            PhoneHome(toaster: toaster, online: true, page: $page)
                .task { await stores.threads.load() }
                .task {
                    try? await Task.sleep(for: .seconds(2.5))
                    for (agentId, text) in thoughts {
                        await stores.agents.apply(.agentThought(AgentThought(agentId: agentId, wakeId: "w", step: 1, text: text, at: .now)))
                    }
                }
                .task {
                    guard let reflowTo else { return }
                    try? await Task.sleep(for: .seconds(5))
                    try? "\(reflowTo)".write(toFile: "\(shotsDir)/../roster.txt", atomically: true, encoding: .utf8)
                    await stores.agents.refresh()
                    await stores.threads.load()
                }
        }
    }
}

/// A sheet's content over the store it reads, once the roster has loaded.
struct AgentsSheetHost<Content: View>: View {
    let services: Services
    @ViewBuilder let content: () -> Content

    var body: some View {
        StoreHost(services: services) { _, _ in
            content().background(Color.bone)
        }
    }
}

extension Scenes {
    /// The Agents screen at every tier of the grid, empty, dark, at an accessibility text size, in landscape, with thoughts, the
    /// legend and the retired agents, and the two-frame scenes that prove the rim and the reflow move.
    @MainActor
    static func agents(_ services: Services) -> [Scene] {
        func page(_ name: String, roster: String, dark: Bool = false, type: DynamicTypeSize? = nil, thoughts: [String: String] = [:], reflowTo: Int? = nil, still: Bool = false, wait: TimeInterval = 7, steps: [Step] = []) -> Scene {
            let host = ScenarioHost(scenario: "normal", roster: roster) { AgentsShellHost(services: services, thoughts: thoughts, reflowTo: reflowTo).dynamicTypeSize(type ?? .large).environment(\.holdsStill, still) }
            return Scene(name: name, view: dark ? AnyView(DarkHost { host }) : AnyView(host), wait: wait, steps: steps)
        }
        func land(_ name: String, roster: String, dark: Bool = false, type: DynamicTypeSize? = nil) -> Scene {
            let host = ScenarioHost(scenario: "normal", roster: roster) { LandscapeShellHost(services: services, page: .dadi).dynamicTypeSize(type ?? .large) }
            return Scene(name: name, view: dark ? AnyView(DarkHost { host }) : AnyView(host), wait: 8, landscape: true)
        }
        func sheet(_ name: String, dark: Bool = false, @ViewBuilder _ content: @escaping () -> some View) -> Scene {
            let host = ScenarioHost(scenario: "normal", roster: "6") { AgentsSheetHost(services: services, content: content) }
            return Scene(name: name, view: dark ? AnyView(DarkHost { host }) : AnyView(host), wait: 4)
        }
        let frames = [Step(tap: "", shot: "agentsMotionB", wait: 0.8), Step(tap: "", shot: "agentsMotionC", wait: 1.6)]
        let reflow = [Step(tap: "", shot: "agentsReflowB", wait: 0.25), Step(tap: "", shot: "agentsReflowC", wait: 0.25), Step(tap: "", shot: "agentsReflowD", wait: 1.2)]
        return [
            page("agentsTier1", roster: "1"), page("agentsTier2", roster: "2"), page("agentsTier4", roster: "4"),
            page("agentsTier6", roster: "6", steps: frames), page("agentsTier9", roster: "9"), page("agentsTier12", roster: "12"),
            page("agentsQuiet", roster: "quiet"),
            page("agentsStill", roster: "6", still: true, steps: frames.map { Step(tap: "", shot: $0.shot.replacingOccurrences(of: "agentsMotion", with: "agentsStill"), wait: $0.wait) }),
            page("agentsTier6Dark", roster: "6", dark: true), page("agentsTier12Dark", roster: "12", dark: true), page("agentsQuietDark", roster: "quiet", dark: true),
            page("agentsTier6Type", roster: "6", type: .accessibility2), page("agentsTier6TypeDark", roster: "6", dark: true, type: .accessibility2),
            page("agentsTier4Thoughts", roster: "4", thoughts: ["cse-300-specialist": "Checking whether the Graph Algorithms quiz moved to Thursday, then the syllabus", "cse-335-specialist": "Reading the diff"]),
            page("agentsReflow", roster: "6", reflowTo: 9, wait: 4.8, steps: reflow),
            sheet("agentsLegend") { PresenceLegend() }, sheet("agentsLegendDark", dark: true) { PresenceLegend() },
            sheet("agentsRetired") { RetiredAgents { _ in } },
            land("landscapeAgentsNow", roster: "6"), land("landscapeAgentsNowDark", roster: "6", dark: true), land("landscapeAgentsNowType", roster: "6", type: .accessibility2),
        ]
    }
}
