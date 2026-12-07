import Foundation

/// The APNs environment a build's tokens belong to: a build run from Xcode is sandbox, TestFlight and the App Store are production.
enum PushEnvironment: String, Codable, Sendable {
    case sandbox
    case production

    /// The environment this build was signed for.
    static var current: PushEnvironment {
        #if DEBUG
        .sandbox
        #else
        .production
        #endif
    }
}

/// The body of POST /push/devices: this phone's APNs token (hex), its environment and its name.
struct PushDevice: Encodable, Equatable, Sendable {
    let token: String
    let environment: PushEnvironment
    let name: String
}

/// Hath's answer to a registration. `push` says whether Hath is set up to send to the token.
struct PushRegistered: Decodable, Equatable, Sendable {
    /// Whether Hath is set up to send pushes.
    enum Push: String, Decodable, Sendable {
        case on
        case off
    }

    let registered: Bool
    let push: Push
}
