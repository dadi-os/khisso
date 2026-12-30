import Foundation
import os

/// TerminalSession is one terminal tab's shell as a screen holds it: it attaches over a ``PtyLink``, hands the shell's
/// bytes to the screen, types and resizes through the link, and says where things stand. A socket that is lost is
/// dialled again after a pause that grows (``pauses``), each try logged; every attach begins with the box's replay, so
/// the screen is whole again without the session keeping anything. After the last try it says the box is out of
/// reach and waits to be asked. A shell that has ended is never dialled again. Stopping detaches; the shell runs on.
@MainActor
@Observable
final class TerminalSession {
    /// Where the session stands.
    enum Phase: Equatable {
        /// The first attach has not answered yet.
        case connecting
        case live
        /// The socket was lost and is being dialled again.
        case reconnecting
        /// The shell ended while attached, or had ended before.
        case ended
        /// The box did not answer after every try; the words say why.
        case unreachable(String)
    }

    private(set) var phase: Phase = .connecting

    /// One thing for the shell: typed bytes, or the screen's new size.
    private enum Outgoing {
        case bytes(Data)
        case size(Int, Int)
    }
    /// Takes the shell's bytes; the screen sets it.
    @ObservationIgnored var output: (Data) -> Void = { _ in }

    @ObservationIgnored private let tab: String
    @ObservationIgnored private let dial: PtyLink.Dialer
    @ObservationIgnored private let pauses: [Double]
    @ObservationIgnored private var link: PtyLink?
    /// What waits to go to the shell, in the order it was typed; one writer per link sends it.
    @ObservationIgnored private var outbox: AsyncStream<Outgoing>.Continuation?
    @ObservationIgnored private var run: Task<Void, Never>?
    /// The screen's size in cells, sent with each attach.
    @ObservationIgnored private var size = (cols: 80, rows: 24)

    /// The seconds waited before each new try after a lost socket.
    nonisolated static let pauses: [Double] = [0.5, 1, 2, 4]
    private static let log = Logger(subsystem: "com.dadi.khisso", category: "terminal")

    /// - Parameters:
    ///   - tab: the terminal tab's id.
    ///   - gone: the tree already says its shell has ended.
    ///   - pauses: the waits between tries; the tests pass short ones.
    init(tab: String, gone: Bool, pauses: [Double] = TerminalSession.pauses, dial: @escaping PtyLink.Dialer) {
        (self.tab, self.dial, self.pauses) = (tab, dial, pauses)
        if gone { phase = .ended }
    }

    /// Attaches, unless the shell has ended or a link is already held or being made.
    func start() {
        guard run == nil, phase != .ended else { return }
        if case .unreachable = phase { phase = .connecting }
        run = Task { [weak self] in await self?.hold() }
    }

    /// Detaches; the shell keeps running.
    func stop() {
        run?.cancel()
        run = nil
        link?.close()
        link = nil
        outbox?.finish()
        outbox = nil
        if phase == .live || phase == .reconnecting { phase = .connecting }
    }

    /// Types `bytes` into the shell; dropped while nothing is attached.
    func send(_ bytes: Data) {
        guard phase == .live else { return }
        outbox?.yield(.bytes(bytes))
    }

    /// Says the screen is `cols` by `rows` now, and at each later attach.
    func resize(cols: Int, rows: Int) {
        guard cols > 0, rows > 0, (cols, rows) != size else { return }
        size = (cols, rows)
        guard phase == .live else { return }
        outbox?.yield(.size(cols, rows))
    }

    /// Holds a link for as long as it can be held, dialling again after each loss.
    private func hold() async {
        var tries = 0
        while !Task.isCancelled {
            do {
                let link = try await dial(tab, size.cols, size.rows)
                if Task.isCancelled { return link.close() }
                self.link = link
                write(through: link)
                for try await event in link.events {
                    switch event {
                    case .output(let bytes):
                        if phase != .live { (phase, tries) = (.live, 0) }
                        output(bytes)
                    case .ended:
                        return finish(.ended)
                    }
                }
                if Task.isCancelled { return }
                throw PtyFault.unreachable("The connection closed.")
            } catch PtyFault.gone {
                return finish(.ended)
            } catch {
                if Task.isCancelled { return }
                link = nil
                outbox?.finish()
                outbox = nil
                let why = if case PtyFault.unreachable(let words) = error { words } else { error.localizedDescription }
                guard tries < pauses.count else { return finish(.unreachable(why)) }
                Self.log.notice("terminal \(self.tab, privacy: .public) lost (\(why, privacy: .public)); try \(tries + 1) of \(self.pauses.count)")
                if phase == .live { phase = .reconnecting }
                try? await Task.sleep(for: .seconds(pauses[tries]))
                tries += 1
            }
        }
    }

    /// Starts the one writer of `link`, which sends what is typed in the order it was typed and stops with the link.
    private func write(through link: PtyLink) {
        outbox?.finish()
        let (waiting, outbox) = AsyncStream<Outgoing>.makeStream()
        self.outbox = outbox
        Task {
            for await next in waiting {
                switch next {
                case .bytes(let bytes): try? await link.send(bytes)
                case .size(let cols, let rows): try? await link.resize(cols, rows)
                }
            }
        }
    }

    /// Ends the hold in `phase`.
    private func finish(_ phase: Phase) {
        self.phase = phase
        link = nil
        outbox?.finish()
        outbox = nil
        run = nil
    }
}
