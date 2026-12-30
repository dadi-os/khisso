import SwiftUI

/// WebLinks is the one rule for where a web link opens. A tapped `https://` link leaves the app for Safari, or the app that
/// owns the address, and iOS puts the way back in the corner: Safari has his sign-ins. Change it here to open pages inside
/// the app instead.
enum WebLinks {
    /// What the link handler answers for a web address.
    static func open(_ url: URL) -> OpenURLAction.Result { .systemAction }
}

/// LinkFault is why a tapped link opened nothing: what it pointed at is gone, or the box did not answer.
struct LinkFault: Identifiable, Equatable {
    /// What went wrong.
    enum Kind: Equatable {
        case tabClosed, agentRetired, agentNotFound, unreachable
    }

    let kind: Kind
    /// What the link pointed at: the link's own words, else the agent's id or the tab's name; empty when nothing is known.
    var name = ""
    /// The link to try again, for a fault that may pass.
    var retry: URL?

    var id: String { "\(kind)\(name)" }

    /// The fault in two or three words.
    var words: String {
        switch kind {
        case .tabClosed: "Tab closed"
        case .agentRetired: "Agent retired"
        case .agentNotFound: "Agent not found"
        case .unreachable: "Can’t reach the box"
        }
    }

    /// The fault of an `agent://` link to `id`, given the roster; nil when the agent can be opened (or the roster is unread).
    static func agent(_ id: String, active: Bool, listed: Bool, rosterRead: Bool) -> LinkFault? {
        guard rosterRead, !active else { return nil }
        return LinkFault(kind: listed ? .agentRetired : .agentNotFound, name: id)
    }

    /// Whether `error` means the box was not reached, rather than that it answered no.
    static func isUnreachable(_ error: Error) -> Bool { error is URLError }
}

/// LinkFaultPopover says a link's fault where the thing would have opened: a short popover with what it pointed at struck
/// through and the fault under it, and Try again when the box may answer next time. A swipe down closes it.
struct LinkFaultPopover: View {
    let fault: LinkFault
    /// Tries the link again.
    let retry: (URL) -> Void

    var body: some View {
        ContentUnavailableView {
            Label {
                if fault.name.isEmpty || fault.kind == .unreachable { Text(fault.words) } else { Text(fault.name).strikethrough() }
            } icon: {
                Image(systemName: symbol)
            }
        } description: {
            if !fault.name.isEmpty, fault.kind != .unreachable { Text(fault.words) }
        } actions: {
            if let url = fault.retry { Button { retry(url) } label: { Text("Try again").fontWeight(.medium) }.buttonStyle(.glass).controlSize(.large) }
        }
        .presentationDetents([.height(Self.height)])
        .presentationDragIndicator(.visible)
        .presentationBackground { FieldBloom().environment(\.holdsStill, true) }
        .accessibilityIdentifier("link-fault")
    }

    private var symbol: String {
        switch fault.kind {
        case .tabClosed: "xmark.rectangle"
        case .agentRetired, .agentNotFound: "person.crop.circle.badge.xmark"
        case .unreachable: "wifi.exclamationmark"
        }
    }

    /// The popover's height: the mark, a name, the fault and a button.
    private static let height: CGFloat = 280
}
