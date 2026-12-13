import AuthenticationServices
import Foundation
import os

/// The credential identities the app keeps in the system's AutoFill store, so QuickType and the credential list know which
/// sites Chaavi has a login, a one-time code or a passkey for. An identity names a site, an account and the item's id; the
/// secret itself is fetched by the extension, after Face ID. The store is replaced whole from the vault each time Chaavi
/// changes and emptied when this device is forgotten. Nothing is stored while Chaavi is not enabled under Settings > General >
/// AutoFill & Passwords: the app logs `autofill_provider_disabled` and the system's own setting is where it is turned on.
struct CredentialIdentities: Sendable {
    private static let log = Logger(subsystem: "com.dadi.khisso", category: "autofill")

    let chaavi: ChaaviClient

    /// The identities for `items`: for each login with a password one per site it lists, with its username (its name when it
    /// has none); one per site for a one-time code; and one per passkey it lists, from the listing's credential id alone, so
    /// no key is read and no use is recorded. The user handle is not listed, so it is empty here; the extension signs with the
    /// stored passkey's own.
    static func identities(for items: [ChaaviItem]) -> [any ASCredentialIdentity] {
        var identities: [any ASCredentialIdentity] = []
        for item in items where item.type == "login" {
            guard let login = item.login else { continue }
            let hosts = AutofillMatch.hosts(of: item)
            if login.hasPassword {
                identities += hosts.map { ASPasswordCredentialIdentity(serviceIdentifier: ASCredentialServiceIdentifier(identifier: $0, type: .domain), user: login.username ?? item.name, recordIdentifier: item.id) }
            }
            if login.hasTotp {
                identities += hosts.map { ASOneTimeCodeCredentialIdentity(serviceIdentifier: ASCredentialServiceIdentifier(identifier: $0, type: .domain), label: item.name, recordIdentifier: item.id) }
            }
            for passkey in login.passkeys ?? [] {
                guard let id = Data(base64Encoded: passkey.credentialId) else { continue }
                identities.append(ASPasskeyCredentialIdentity(relyingPartyIdentifier: passkey.rpId, userName: passkey.userName ?? login.username ?? item.name, credentialID: id, userHandle: Data(), recordIdentifier: item.id))
            }
        }
        return identities
    }

    /// Replaces the system's identities with what the vault holds now. Failures are logged, never thrown: AutoFill is a
    /// convenience, and the next change replaces the store again.
    func sync() async {
        let store = ASCredentialIdentityStore.shared
        guard await store.state().isEnabled else {
            Self.log.info("code=autofill_provider_disabled")
            return
        }
        let items: [ChaaviItem]
        do {
            items = try await chaavi.items()
        } catch {
            Self.log.error("code=autofill_vault_unread \(error.localizedDescription, privacy: .public)")
            return
        }
        do {
            try await store.replaceCredentialIdentities(Self.identities(for: items))
        } catch {
            Self.log.error("code=autofill_identities_not_saved \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Removes every identity, as forgetting this device does.
    static func clear() async {
        do {
            try await ASCredentialIdentityStore.shared.removeAllCredentialIdentities()
        } catch {
            log.error("code=autofill_identities_not_cleared \(error.localizedDescription, privacy: .public)")
        }
    }
}
