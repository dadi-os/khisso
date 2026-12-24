import Foundation
import os

/// Follows a service's event stream for as long as the task runs, reopening it whenever it drops. The streams do not replay
/// what happened while they were down, so every (re)connect is announced to `connected`, which reads the service again.
/// A drop or a silent stream is logged and retried after a delay that doubles from one second up to thirty.
struct ReconnectingStream<Element: Sendable>: Sendable {
    /// The service, for the log.
    let name: String
    /// Opens the stream; called again after each drop.
    let open: @Sendable () async throws -> AsyncThrowingStream<Element, Error>

    /// The first wait before reopening a stream.
    static var firstDelay: Duration { .seconds(1) }
    /// The longest wait between reopenings.
    static var longestDelay: Duration { .seconds(30) }

    /// The wait from which a stream that keeps dropping lights a warning, as on Thaali; a single drop is not one.
    static var lightAfter: Duration { .seconds(15) }

    /// The wait after a delay of `delay` did not bring the stream back.
    static func next(after delay: Duration) -> Duration { min(delay * 2, longestDelay) }

    private static var log: Logger { Logger(subsystem: "com.dadi.khisso", category: "stream") }

    /// Runs until cancelled. `connected` runs after each successful open and may throw, which counts as the stream failing;
    /// `received` runs for each element; `dropped` runs with the reason each time the stream stops.
    @MainActor
    func run(
        connected: () async throws -> Void,
        received: (Element) async -> Void,
        dropped: (String) -> Void = { _ in }
    ) async {
        var delay = Self.firstDelay
        while !Task.isCancelled {
            do {
                let elements = try await open()
                try await connected()
                Health.shared.clear(Health.streams + name)
                delay = Self.firstDelay
                for try await element in elements { await received(element) }
            } catch is CancellationError {
                return
            } catch {
                let reason = "\(name) live updates stopped: \(error.localizedDescription)"
                Self.log.warning("\(reason, privacy: .public); reopening in \(delay.components.seconds) s")
                dropped(reason)
                if delay >= Self.lightAfter {
                    Health.shared.set(.init(key: Health.streams + name, symbol: "bolt.horizontal", label: "\(name) not live", detail: "\(reason). Trying again."))
                }
            }
            do { try await Task.sleep(for: delay) } catch { return }
            delay = Self.next(after: delay)
        }
    }
}
