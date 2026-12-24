import MarkdownView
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

/// Draws a Markdown link to an agent: its name in the link's ink, opening the agent's page; once the roster is read and the
/// agent is not in it or is retired, the name is struck through and followed by "Agent retired".
struct AgentLinkRenderer: MarkdownLinkRenderer {
    func makeBody(configuration: MarkdownLinkRendererConfiguration) -> some View {
        AgentLinkView(configuration: configuration)
    }
}

private struct AgentLinkView: View {
    let configuration: MarkdownLinkRendererConfiguration

    @Environment(\.openURL) private var openURL
    @Environment(AgentsStore.self) private var agents: AgentsStore?

    var body: some View {
        if let link = AgentLink(href: configuration.url.absoluteString) {
            let retired = agents?.isRetired(link.id) ?? false
            Button { openURL(configuration.url) } label: {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.x1) {
                    configuration.label.strikethrough(retired).opacity(retired ? 0.7 : 1).lineLimit(2)
                    if retired { Text("Agent retired").font(.caption).foregroundStyle(.inkMuted) }
                }
                .foregroundStyle(Color.linkInk)
            }
            .buttonStyle(.plain)
            .disabled(retired)
            .accessibilityHint("Opens the agent's page")
            .accessibilityAddTraits(.isLink)
        } else {
            configuration.label
        }
    }
}
