import SwiftUI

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
