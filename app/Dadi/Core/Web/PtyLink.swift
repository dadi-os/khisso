import Foundation

/// What a terminal's socket says: bytes for the screen, or that the shell itself has ended.
enum PtyEvent: Sendable, Equatable {
    case output(Data)
    case ended
}

/// Why a terminal's socket could not be opened or was lost.
enum PtyFault: Error, Equatable {
    /// The shell has ended; nothing brings it back (Nas's 409 `terminal_gone`).
    case gone
    /// The box did not answer, or the socket closed without the shell ending.
    case unreachable(String)
}

/// PtyLink is one attachment to a terminal tab's shell on the box (Nas's `GET /web/tabs/{id}/pty`): the bytes the shell
/// writes, of which the first lot is a replay that clears the screen and draws the last lines again, and the ways to
/// type into it, say the screen's size and let go. Letting go detaches only: the shell keeps running.
struct PtyLink: Sendable {
    /// What the shell writes until the link ends; it throws when the socket is lost.
    let events: AsyncThrowingStream<PtyEvent, Error>
    /// Types bytes into the shell.
    let send: @Sendable (Data) async throws -> Void
    /// Says the screen is `cols` by `rows`.
    let resize: @Sendable (_ cols: Int, _ rows: Int) async throws -> Void
    /// Detaches.
    let close: @Sendable () -> Void

    /// Opens a link to tab `id` for a screen of `cols` by `rows`.
    typealias Dialer = @Sendable (_ tab: String, _ cols: Int, _ rows: Int) async throws -> PtyLink

    #if DEBUG
    /// A shell played from a script in place of the box's, set by the fixture shell and the tests: a URL protocol
    /// stub cannot answer a websocket.
    nonisolated(unsafe) static var scripted: Dialer?
    #endif
}
