import Foundation

/// How the app shows the one `Connection` state: nothing when online, the full-screen connecting view only until the first
/// connection, then a quiet state over the Home that stays on screen. It reads only the state, the time since the connection
/// was interrupted and whether it was ever online, so a VPN extension that later replaces the embedded node drives it unchanged.
enum ReconnectPresentation: Equatable {
    /// Online, or not joined yet (Join owns the screen): nothing to add.
    case none
    /// Never online since launch: the full-screen connecting view, with its failure card.
    case splash
    /// Reconnecting for less than `quietFor`: a small pulsing mark, no words, no button.
    case pulse
    /// Still not back after `quietFor`: a quiet "Reconnecting…" line with Retry.
    case line
    /// The node could not start: the failure card over Home.
    case failure(String)

    /// How long the pulse alone is shown before the line says so.
    static let quietFor: TimeInterval = 8

    /// The presentation for `state`, `elapsed` seconds after the connection was interrupted.
    static func of(_ state: Connection.State, everOnline: Bool, elapsed: TimeInterval) -> ReconnectPresentation {
        switch state {
        case .needsSetup, .online:
            .none
        case .connecting:
            everOnline ? (elapsed < quietFor ? .pulse : .line) : .splash
        case .failed(let message):
            everOnline ? .failure(message) : .splash
        }
    }
}
