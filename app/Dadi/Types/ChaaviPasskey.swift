import Foundation

/// A login's first passkey from POST /v1/items/:id/passkey: what a WebAuthn assertion needs. Binary fields are standard
/// base64. The private key is a secret: it is never logged and never kept.
struct ChaaviPasskey: Decodable, Sendable, Equatable {
    /// The credential id, base64.
    let credentialId: String
    /// The relying party, e.g. "github.com".
    let rpId: String
    /// The ECDSA P-256 private key as PKCS#8 DER, base64.
    let privateKey: String
    /// The user handle, base64; empty for a passkey that is not discoverable.
    let userHandle: String
    /// The signature counter stored with the passkey.
    let signCount: Int
    /// Whether the passkey is discoverable, so a site can ask for it without naming an account.
    let resident: Bool

    /// The credential id's bytes; nil when it is not base64.
    var credentialID: Data? { Data(base64Encoded: credentialId) }
    /// The user handle's bytes; nil when it is not base64.
    var userHandleBytes: Data? { Data(base64Encoded: userHandle) }
    /// The private key's DER bytes; nil when it is not base64.
    var privateKeyBytes: Data? { Data(base64Encoded: privateKey) }
}
