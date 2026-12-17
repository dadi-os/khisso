import SwiftUI

/// LiveStatus is the open live pill's pinned top: what Hath says the agent is doing now, for how long, and what it waits
/// on. It stays in view while the body under it scrolls. Working reads "Now" with the activity sentence ("Working" alone
/// before Hath has one); waiting reads "Waiting on" with each agent or helper on its own row, its name in ink and the
/// helper's page and status quieter beside it, or "Waiting" with Hath's sentence when it names no target. The time spent
/// in the state sits at the right of the first line and counts on. All of it is Hath's presence for the agent (`state`,
/// `activity`, `waiting_on`, `since`); nothing is read from the conversation.
struct LiveStatus: View {
    let presence: Presence
    /// An agent's name by its id.
    let name: (String) -> String

    /// One thing the agent waits on: who or what, and the quieter detail beside it.
    struct Row: Equatable {
        let name: String
        let detail: String
    }

    /// The first line's quiet label.
    static func head(_ presence: Presence) -> String {
        if presence.state == .waiting { return presence.waitingOn.isEmpty ? "Waiting" : "Waiting on" }
        return presence.activity == nil ? "Working" : "Now"
    }

    /// Hath's sentence, when the rows do not already say it: the activity while working, and while waiting on nothing named.
    static func line(_ presence: Presence) -> String? {
        presence.state == .waiting && !presence.waitingOn.isEmpty ? nil : presence.activity
    }

    /// What a waiting agent waits on, a row each in Hath's order: an agent by its name, a helper by its kind with its page
    /// and what Nas says of it.
    static func rows(_ presence: Presence, name: (String) -> String) -> [Row] {
        guard presence.state == .waiting else { return [] }
        return presence.waitingOn.map { target in
            switch target.kind {
            case .agent: Row(name: target.agentId.map(name) ?? "an agent", detail: "")
            case .helper: Row(name: "\(target.helper ?? "a") helper", detail: [target.host, target.status].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.x1) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.x2) {
                Text(Self.head(presence)).foregroundStyle(.inkFaint)
                Spacer(minLength: 0)
                if let since = presence.since {
                    TimelineView(.periodic(from: since, by: 1)) { context in
                        let span = RelativeAge.span(context.date.timeIntervalSince(since))
                        Text(span).monospacedDigit().foregroundStyle(.inkFaint).accessibilityLabel("for \(RelativeAge.spoken(span))")
                    }
                }
            }
            .font(.caption)
            if let line = Self.line(presence), !line.isEmpty {
                Text(line).font(.footnote).foregroundStyle(.ink).fixedSize(horizontal: false, vertical: true)
            }
            ForEach(Array(Self.rows(presence, name: name).enumerated()), id: \.offset) { _, row in
                HStack(alignment: .firstTextBaseline, spacing: Spacing.x2) {
                    Text(row.name).foregroundStyle(.ink).lineLimit(1).layoutPriority(1)
                    Spacer(minLength: 0)
                    Text(row.detail).foregroundStyle(.inkMuted).lineLimit(1).truncationMode(.middle)
                }
                .font(.footnote)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
