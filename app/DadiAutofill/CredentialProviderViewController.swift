import AuthenticationServices
import SwiftUI
import UIKit
import os

/// Chaavi as the phone's AutoFill provider. The system asks for a credential, either by name (the identity the app stored) or
/// through a list for a field; a request that names a login runs Face ID, reads the secret from Chaavi at `chaavi.dadi` over the
/// device VPN, and hands it back. Nothing is filled without Face ID, so a request without interaction fails as needing it.
/// A secret is never logged; failures are logged under stable codes.
final class CredentialProviderViewController: ASCredentialProviderViewController {
    private static let log = Logger(subsystem: "com.dadi.khisso.autofill", category: "autofill")

    private let chaavi = ChaaviClient(session: URLSession(configuration: .ephemeral), actor: "khisso-autofill")
    private let vault = VaultLock()
    private var model: AutofillModel?

    override func prepareCredentialList(for serviceIdentifiers: [ASCredentialServiceIdentifier]) {
        show(AutofillModel(purpose: .passwords, identifiers: serviceIdentifiers.map(\.identifier)))
    }

    override func prepareCredentialList(for serviceIdentifiers: [ASCredentialServiceIdentifier], requestParameters: ASPasskeyCredentialRequestParameters) {
        let ask = PasskeyAsk(relyingParty: requestParameters.relyingPartyIdentifier, clientDataHash: requestParameters.clientDataHash, allowedCredentials: requestParameters.allowedCredentials)
        show(AutofillModel(purpose: .passkeys(ask), identifiers: [requestParameters.relyingPartyIdentifier] + serviceIdentifiers.map(\.identifier)))
    }

    override func prepareOneTimeCodeCredentialList(for serviceIdentifiers: [ASCredentialServiceIdentifier]) {
        show(AutofillModel(purpose: .oneTimeCodes, identifiers: serviceIdentifiers.map(\.identifier)))
    }

    override func provideCredentialWithoutUserInteraction(for credentialRequest: any ASCredentialRequest) {
        extensionContext.cancelRequest(withError: ASExtensionError(.userInteractionRequired))
    }

    override func prepareInterfaceToProvideCredential(for credentialRequest: any ASCredentialRequest) {
        view.backgroundColor = .systemBackground
        Task { await provide(credentialRequest) }
    }

    override func prepareInterface(forPasskeyRegistration registrationRequest: any ASCredentialRequest) {
        Self.log.error("code=autofill_passkey_registration_unsupported")
        extensionContext.cancelRequest(withError: NSError(domain: ASExtensionErrorDomain, code: ASExtensionError.failed.rawValue, userInfo: [ASExtensionLocalizedFailureReasonErrorKey: "Chaavi can't save a new passkey yet."]))
    }

    // MARK: Listing

    private func show(_ model: AutofillModel) {
        self.model = model
        let list = AutofillList(model: model, pick: { [weak self] item in
            guard let self else { return }
            Task { await self.choose(item) }
        }, cancel: { [weak self] in
            self?.extensionContext.cancelRequest(withError: ASExtensionError(.userCanceled))
        })
        let hosting = UIHostingController(rootView: list)
        addChild(hosting)
        hosting.view.frame = view.bounds
        hosting.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(hosting.view)
        hosting.didMove(toParent: self)
        Task { await model.load(from: chaavi) }
    }

    /// Fills `item` for what the list was opened for, after Face ID.
    private func choose(_ item: ChaaviItem) async {
        guard let model else { return }
        do {
            try await vault.reconfirm()
            switch model.purpose {
            case .passwords:
                try await complete(password: item.id)
            case .oneTimeCodes:
                try await complete(code: item.id)
            case .passkeys(let ask):
                if item.login?.passkeys?.contains(where: { $0.rpId == ask.relyingParty }) == true {
                    try await complete(passkeyOf: item.id, for: ask)
                } else {
                    try await complete(password: item.id)
                }
            }
            model.problem = nil
        } catch {
            model.problem = fail(error, code: "autofill_pick_failed")
        }
    }

    // MARK: Providing by name

    /// Answers a request that names an item: Face ID, then the secret, then the system; any failure ends the request.
    private func provide(_ request: any ASCredentialRequest) async {
        do {
            guard let itemId = request.credentialIdentity.recordIdentifier else { throw ASExtensionError(.credentialIdentityNotFound) }
            try await vault.reconfirm()
            switch request.type {
            case .password:
                try await complete(password: itemId)
            case .oneTimeCode:
                try await complete(code: itemId)
            case .passkeyAssertion:
                guard let passkey = request as? ASPasskeyCredentialRequest, let identity = passkey.credentialIdentity as? ASPasskeyCredentialIdentity else { throw ASExtensionError(.failed) }
                try await complete(passkeyOf: itemId, for: PasskeyAsk(relyingParty: identity.relyingPartyIdentifier, clientDataHash: passkey.clientDataHash, allowedCredentials: [identity.credentialID]))
            default:
                throw ASExtensionError(.failed)
            }
        } catch {
            extensionContext.cancelRequest(withError: asExtensionError(error, code: "autofill_provide_failed"))
        }
    }

    private func complete(password itemId: String) async throws {
        let login = try await chaavi.login(of: itemId)
        _ = await extensionContext.completeRequest(withSelectedCredential: ASPasswordCredential(user: login.username ?? "", password: login.password))
    }

    private func complete(code itemId: String) async throws {
        let totp = try await chaavi.totp(of: itemId)
        _ = await extensionContext.completeOneTimeCodeRequest(using: ASOneTimeCodeCredential(code: totp.code))
    }

    private func complete(passkeyOf itemId: String, for ask: PasskeyAsk) async throws {
        let assertion = try PasskeyAssertion.sign(try await chaavi.passkey(of: itemId), for: ask)
        let credential = ASPasskeyAssertionCredential(userHandle: assertion.userHandle, relyingParty: assertion.relyingParty, signature: assertion.signature, clientDataHash: ask.clientDataHash, authenticatorData: assertion.authenticatorData, credentialID: assertion.credentialID)
        _ = await extensionContext.completeAssertionRequest(using: credential)
    }

    // MARK: Failures

    /// What the list says when a pick failed; logged under a stable code.
    private func fail(_ error: Error, code: String) -> String {
        Self.log.error("code=\(Self.code(of: error, fallback: code), privacy: .public)")
        return (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
    }

    /// The error a request ends with: Face ID cancelled is the user cancelling, a missing item is a missing identity.
    private func asExtensionError(_ error: Error, code: String) -> NSError {
        Self.log.error("code=\(Self.code(of: error, fallback: code), privacy: .public)")
        if let refusal = error as? VaultLock.Refused {
            return ASExtensionError(refusal.reason == .cancelled ? .userCanceled : .failed) as NSError
        }
        if let service = error as? ServiceError, service.status == 404 { return ASExtensionError(.credentialIdentityNotFound) as NSError }
        if let extensionError = error as? ASExtensionError { return extensionError as NSError }
        return ASExtensionError(.failed) as NSError
    }

    private static func code(of error: Error, fallback: String) -> String {
        switch error {
        case let failure as PasskeyAssertion.Failure: failure.code
        case let service as ServiceError: "autofill_chaavi_\(service.type)"
        case is VaultLock.Refused: "autofill_face_id_refused"
        default: fallback
        }
    }
}
