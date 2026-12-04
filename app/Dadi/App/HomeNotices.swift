import SwiftUI

/// Posts what the stores report on the home pages to the notice stream: a stale agent list, what a Stop came to and an
/// utterance the router failed to route. The Agents page shows the failures inline (`HomeProblems`).
private struct HomeNotices: ViewModifier {
    let notices: Notices

    @Environment(ThreadsStore.self) private var threads
    @Environment(AgentsStore.self) private var agents

    func body(content: Content) -> some View {
        content
            .onChange(of: threads.sideProblem) { _, problem in sideProblem(problem) }
            .onChange(of: agents.sideProblem) { _, problem in sideProblem(problem) }
            .onChange(of: agents.stopNotice) { _, stop in
                guard let stop, let line = HomeProblems.stop(stop, name: threads.name(of: stop.agentId)) else { return }
                notices.post(Notice(key: "stop-\(stop.agentId)", title: line.title, detail: line.detail, symbol: line.failure ? "exclamationmark.triangle.fill" : "stop.circle", failure: line.failure))
            }
            .onChange(of: threads.routerFailure) { _, failure in
                guard let failure else { return }
                notices.post(Notice(key: "router-failed", title: "Dadi could not route a message", detail: failure.message, symbol: "exclamationmark.triangle.fill", failure: true))
            }
    }

    private func sideProblem(_ problem: String?) {
        guard let problem else { return }
        notices.post(Notice(key: "side-problem", title: "Agents may be out of date", detail: problem, symbol: "exclamationmark.triangle.fill", failure: true))
    }
}

/// HomeProblems is what the Agents page says inline about the stores' failures, one line each: why the list may be out of
/// date, a router failure, and a Stop that failed or left helper tasks running. Each line lasts until the store clears it.
enum HomeProblems {
    /// A Stop's outcome as a title, its detail and whether it failed; nil while there is nothing to say.
    static func stop(_ stop: StopNotice, name: String) -> (title: String, detail: String?, failure: Bool)? {
        if let error = stop.error { return ("Could not stop \(name)", error, true) }
        if let failed = stop.result?.haltFailed, !failed.isEmpty {
            let detail = failed.map { "\($0.task): \($0.error)" }.joined(separator: "\n")
            return ("Stopped \(name), but \(failed.count == 1 ? "a helper task" : "\(failed.count) helper tasks") kept running", detail, true)
        }
        if stop.result != nil { return ("Stopped \(name)", nil, false) }
        return nil
    }

    /// The failure lines to show on the Agents page, in this order.
    @MainActor
    static func lines(threads: ThreadsStore, agents: AgentsStore) -> [String] {
        var lines: [String] = []
        if let problem = threads.sideProblem ?? agents.sideProblem { lines.append(problem) }
        if let failure = threads.routerFailure { lines.append("Dadi could not route a message: \(failure.message)") }
        if let stop = agents.stopNotice, let line = Self.stop(stop, name: threads.name(of: stop.agentId)), line.failure {
            lines.append([line.title, line.detail].compactMap(\.self).joined(separator: ": "))
        }
        return lines
    }
}

extension View {
    /// Posts the home stores' outcomes to `notices`.
    func homeNotices(_ notices: Notices) -> some View {
        modifier(HomeNotices(notices: notices))
    }
}
