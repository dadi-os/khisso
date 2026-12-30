import SwiftUI

/// A link to an agent, as messages carry them: `agent://` and the agent's id.
struct AgentLink: Hashable {
    static let scheme = "agent://"

    let id: String

    /// Reads a link target as an agent writes it; nil for anything that is not `agent://` and an id.
    init?(href: String) {
        guard href.hasPrefix(Self.scheme), let id = String(href.dropFirst(Self.scheme.count)).removingPercentEncoding,
              !id.isEmpty, !id.contains(where: { $0 == "/" || $0 == "?" || $0 == "#" || $0.isWhitespace }) else { return nil }
        self.id = id
    }
}

extension EnvironmentValues {
    /// Opens an agent's page from an `agent://` link. The Home screen provides it, since it owns the page.
    @Entry var openAgent: (@MainActor (String) -> Void)? = nil
}

extension AgentsStore {
    /// Whether the roster is read and has no agent that can still be messaged under `id`: retired or never there. False
    /// while the roster is unread.
    func isRetired(_ id: String) -> Bool { !agents.isEmpty && !isActive(id) }
}
