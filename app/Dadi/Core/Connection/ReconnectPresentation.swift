import Foundation

/// How the app shows the one `Connection` state: nothing when online, the full-screen connecting view only until the first
/// connection, then a quiet state over the Home that stays on screen. It reads only the state, the time since the connection
/// was interrupted and whether it was ever online, so a VPN extension that later replaces the embedded node drives it unchanged.
enum ReconnectPresentation: Equatable {
    /// Connected, or not joined yet (Join owns the screen): nothing to add.
    case none
    /// Checking the tunnel, never connected since launch, down, an attempt that failed, or powered off: the full-screen
    /// mark, with power and Forget once dadi is down.
    case splash
    /// Reconnecting for less than `quietFor`: a small pulsing mark, no words, no button.
    case pulse
    /// Still not back after `quietFor`: a quiet "Reconnecting…" line, which asks for a fresh attempt when tapped.
    case line

    /// How long the pulse alone is shown before the line says so.
    static let quietFor: TimeInterval = 8

    /// The presentation for `state`, `elapsed` seconds after the connection was interrupted.
    static func of(_ state: Connection.State, everOnline: Bool, elapsed: TimeInterval) -> ReconnectPresentation {
        switch state {
        case .needsSetup, .connected:
            .none
        case .connecting:
            everOnline ? (elapsed < quietFor ? .pulse : .line) : .splash
        case .checking, .disconnected, .failed, .off:
            .splash
        }
    }
}
