import Foundation

/// A login's username and password from POST /v1/items/:id/login, the pair AutoFill fills. The password is a secret: it is
/// never logged and never kept.
struct ChaaviLogin: Decodable, Sendable, Equatable {
    /// The login's username; nil when it has none.
    let username: String?
    let password: String
}
