import CryptoKit
import Foundation

/// What a site asks of a passkey: the relying party, the hash of the client data to sign and the credential ids it will
/// accept (none when it accepts any).
struct PasskeyAsk: Sendable, Equatable {
    let relyingParty: String
    let clientDataHash: Data
    let allowedCredentials: [Data]

    /// Whether `passkey` answers this ask: its site is the relying party and, when the site named credentials, it is one.
    func accepts(_ passkey: ChaaviPasskey) -> Bool {
        guard passkey.rpId == relyingParty else { return false }
        guard !allowedCredentials.isEmpty else { return true }
        return passkey.credentialID.map(allowedCredentials.contains) ?? false
    }
}

/// A WebAuthn assertion signed with a Chaavi passkey: the authenticator data, the ES256 signature over it and the client data
/// hash, and the ids the system hands back to the site.
struct PasskeyAssertion: Sendable, Equatable {
    let relyingParty: String
    let authenticatorData: Data
    let signature: Data
    let credentialID: Data
    let userHandle: Data

    /// Why a passkey could not sign.
    enum Failure: Error, Equatable {
        /// The key, credential id or user handle is not what Chaavi should hold.
        case unreadable
        /// The passkey is for another site or credential than the ask.
        case mismatch

        /// The stable code the extension logs.
        var code: String {
            switch self {
            case .unreadable: "passkey_unreadable"
            case .mismatch: "passkey_mismatch"
            }
        }
    }

    /// Authenticator data flags: user present, user verified (Face ID ran), backup eligible and backed up, as a synced
    /// passkey states them.
    static let flags: UInt8 = 0x01 | 0x04 | 0x08 | 0x10

    /// `passkey` answering `ask`: SHA-256 of the relying party, the flags and the stored signature counter, signed with the
    /// passkey's key together with the client data hash.
    static func sign(_ passkey: ChaaviPasskey, for ask: PasskeyAsk) throws -> PasskeyAssertion {
        guard ask.accepts(passkey) else { throw Failure.mismatch }
        guard let der = passkey.privateKeyBytes, let id = passkey.credentialID, let handle = passkey.userHandleBytes,
              let key = try? P256.Signing.PrivateKey(derRepresentation: der) else { throw Failure.unreadable }
        var data = Data(SHA256.hash(data: Data(passkey.rpId.utf8)))
        data.append(flags)
        withUnsafeBytes(of: UInt32(truncatingIfNeeded: passkey.signCount).bigEndian) { data.append(contentsOf: $0) }
        guard let signature = try? key.signature(for: data + ask.clientDataHash) else { throw Failure.unreadable }
        return PasskeyAssertion(relyingParty: passkey.rpId, authenticatorData: data, signature: signature.derRepresentation, credentialID: id, userHandle: handle)
    }
}
