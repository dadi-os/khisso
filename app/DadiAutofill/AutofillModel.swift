import Foundation
import Observation

/// What the credential list shows while the extension runs: the vault's logins the request can use, whether they have been
/// read, and the last thing that went wrong.
@MainActor
@Observable
final class AutofillModel {
    /// What was asked for, which decides the logins the list offers.
    enum Purpose: Equatable {
        case passwords
        case oneTimeCodes
        /// A passkey sign-in, with the ask the site made; its logins with a passkey for the site come first.
        case passkeys(PasskeyAsk)
    }

    let purpose: Purpose
    /// The sites the field belongs to, most specific first.
    let identifiers: [String]
    private(set) var items: [ChaaviItem] = []
    private(set) var loaded = false
    private(set) var unreadable: String?
    /// Why the last pick failed; shown above the list.
    var problem: String?

    /// A list for `purpose` over the sites `identifiers` name.
    init(purpose: Purpose, identifiers: [String]) {
        self.purpose = purpose
        self.identifiers = identifiers
    }

    /// Reads the vault and keeps the logins the purpose can use.
    func load(from chaavi: ChaaviClient) async {
        do {
            items = try await chaavi.items().filter(offers)
            unreadable = nil
        } catch is CancellationError {
            return
        } catch {
            unreadable = error.localizedDescription
        }
        loaded = true
    }

    /// The logins that fit the sites asked for, then the rest, narrowed by `query`.
    func ordered(query: String) -> (matches: [ChaaviItem], rest: [ChaaviItem]) {
        let narrowed = items.filter { AutofillMatch.matches($0, query: query) }
        switch purpose {
        case .passkeys(let ask):
            let own = narrowed.filter { $0.login?.passkeys?.contains { $0.rpId == ask.relyingParty } == true }
            let others = AutofillMatch.order(narrowed.filter { item in !own.contains { $0.id == item.id } }, for: identifiers)
            return (own + others.matches, others.rest)
        default:
            return AutofillMatch.order(narrowed, for: identifiers)
        }
    }

    /// Whether the purpose can use `item`.
    private func offers(_ item: ChaaviItem) -> Bool {
        guard item.type == "login", let login = item.login else { return false }
        switch purpose {
        case .passwords: return login.hasPassword
        case .oneTimeCodes: return login.hasTotp
        case .passkeys(let ask): return login.hasPassword || login.passkeys?.contains { $0.rpId == ask.relyingParty } == true
        }
    }
}
