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
            .onChange(of: agents.runFailure) { _, failure in
                guard let failure else { return }
                let name = threads.name(of: failure.agentId)
                toaster.show(Toast(key: "run-failed-\(failure.agentId)", title: "\(name)'s run failed", detail: "Its activity has the reason.", symbol: "exclamationmark.triangle.fill", failure: true) { openAgent(failure.agentId) })
            }
            .onChange(of: agents.stopNotice) { _, notice in
                guard let notice else { return }
                let name = threads.name(of: notice.agentId)
                let key = "stop-\(notice.agentId)"
                if let error = notice.error {
                    toaster.show(Toast(key: key, title: "Could not stop \(name)", detail: error, symbol: "exclamationmark.triangle.fill", failure: true, sticky: true))
                } else if let failed = notice.result?.haltFailed, !failed.isEmpty {
                    let detail = failed.map { "\($0.task): \($0.error)" }.joined(separator: "\n")
                    toaster.show(Toast(key: key, title: "Stopped \(name), but \(failed.count == 1 ? "a helper task" : "\(failed.count) helper tasks") kept running", detail: detail, symbol: "exclamationmark.triangle.fill", failure: true, sticky: true))
                } else if notice.result != nil {
                    toaster.show(Toast(key: key, title: "Stopped \(name)", symbol: "stop.circle"))
                } else {
                    toaster.show(Toast(key: key, title: "Stopping \(name)…", symbol: "stop.circle"))
                }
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
    /// Toasts what the stores report on the page: a stale agent list, a failed run, what a Stop came to (its failures stay
    /// until tapped) and a router run that failed on another device.
    func homeToasts(_ toaster: Toaster, routerSending: Bool, openAgent: @escaping (String) -> Void) -> some View {
        modifier(HomeToasts(toaster: toaster, routerSending: routerSending, openAgent: openAgent))
    }
}
