import SwiftUI

private struct HomeToasts: ViewModifier {
    let toaster: Toaster
    let routerSending: Bool
    let openAgent: (String) -> Void

    @Environment(ThreadsStore.self) private var threads
    @Environment(AgentsStore.self) private var agents

    func body(content: Content) -> some View {
        content
            .onChange(of: threads.sideProblem) { _, problem in sideProblem(problem) }
            .onChange(of: agents.sideProblem) { _, problem in sideProblem(problem) }
            .onChange(of: agents.wakeFailure) { _, failure in
                guard let failure else { return }
                let name = threads.name(of: failure.agentId)
                toaster.show(Toast(key: "wake-failed-\(failure.agentId)", title: "\(name)'s run failed", detail: "Its activity has the reason.", symbol: "exclamationmark.triangle.fill", failure: true) { openAgent(failure.agentId) })
            }
            .onChange(of: threads.routerFailure) { _, failure in
                guard let failure, !routerSending else { return }
                toaster.show(Toast(key: "router-failed", title: "Dadi could not route a message", detail: failure.message, symbol: "exclamationmark.triangle.fill", failure: true))
            }
    }

    private func sideProblem(_ problem: String?) {
        guard let problem else { return }
        toaster.show(Toast(key: "side-problem", title: "Agents may be out of date", detail: problem, symbol: "exclamationmark.triangle.fill", failure: true))
    }
}

extension View {
    /// Toasts the problems the stores report on the page: a stale agent list, a failed run and a router run that failed on
    /// another device.
    func homeToasts(_ toaster: Toaster, routerSending: Bool, openAgent: @escaping (String) -> Void) -> some View {
        modifier(HomeToasts(toaster: toaster, routerSending: routerSending, openAgent: openAgent))
    }
}
