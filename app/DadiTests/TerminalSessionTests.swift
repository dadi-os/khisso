import Foundation
import Testing
@testable import Khisso

/// A terminal session against the scripted shell: attach and replay, typing, a lost socket coming back, a box that
/// stops answering, and a shell that ends.
@MainActor
@Suite(.serialized)
struct TerminalSessionTests {
    /// A session on a fresh scripted shell, with what it drew gathered as text.
    @MainActor
    private final class Screen {
        var text = ""
        let session: TerminalSession

        init(tab: String = "t-shell", gone: Bool = false, pauses: [Double] = [0.01, 0.01]) {
            session = TerminalSession(tab: tab, gone: gone, pauses: pauses, dial: ScriptedShell.dial)
            session.output = { [weak self] in self?.text += String(decoding: $0, as: UTF8.self) }
        }

        /// Waits until `done` holds, for at most two seconds.
        func until(_ done: (Screen) -> Bool) async {
            for _ in 0..<200 where !done(self) { try? await Task.sleep(for: .milliseconds(10)) }
        }
    }

    init() {
        ScriptedShell.reset()
        ScriptedShell.comeback = .milliseconds(30)
    }

    @Test func anAttachReplaysAndTypingReachesTheShell() async {
        let screen = Screen()
        #expect(screen.session.phase == .connecting)
        screen.session.start()
        await screen.until { $0.session.phase == .live }
        #expect(screen.session.phase == .live)
        #expect(screen.text.hasPrefix("\u{1B}[2J\u{1B}[H") && screen.text.contains("Last login"), "the first bytes clear the screen and draw what was there")
        screen.session.send(Data("ls\r".utf8))
        await screen.until { $0.text.contains("command not found: ls") }
        #expect(screen.text.contains("command not found: ls"))
        screen.session.stop()
    }

    @Test func aLostSocketIsDialledAgainAndTheScreenIsReplayed() async {
        let screen = Screen()
        screen.session.start()
        await screen.until { $0.session.phase == .live }
        screen.session.send(Data("echo kept\r".utf8))
        await screen.until { $0.text.contains("\r\nkept\r\n") }
        screen.text = ""
        screen.session.send(Data("drop\r".utf8))
        await screen.until { $0.session.phase == .reconnecting }
        #expect(screen.session.phase == .reconnecting, "the loss is said while the last screen stays")
        await screen.until { $0.session.phase == .live }
        #expect(screen.session.phase == .live)
        #expect(screen.text.contains("\u{1B}[2J") && screen.text.contains("echo kept"), "the new attach replays what the shell held")
        screen.session.stop()
    }

    @Test func aBoxThatStopsAnsweringIsSaidAfterTheLastTryAndTryAgainAttaches() async {
        let screen = Screen(pauses: [0.01, 0.01, 0.01, 0.01])
        screen.session.start()
        await screen.until { $0.session.phase == .live }
        screen.session.send(Data("offline\r".utf8))
        await screen.until { if case .unreachable = $0.session.phase { true } else { false } }
        #expect(screen.session.phase == .unreachable("The box did not answer."))
        screen.session.send(Data("lost\r".utf8))
        screen.text = ""
        screen.session.start()
        await screen.until { $0.session.phase == .live }
        #expect(screen.session.phase == .live && !screen.text.contains("lost"), "nothing typed while out of reach is sent later")
        screen.session.stop()
    }

    @Test func aShellThatEndsIsNeverDialledAgain() async {
        let screen = Screen()
        screen.session.start()
        await screen.until { $0.session.phase == .live }
        screen.session.send(Data("exit\r".utf8))
        await screen.until { $0.session.phase == .ended }
        #expect(screen.session.phase == .ended && screen.text.contains("[Process completed]"))
        screen.session.start()
        try? await Task.sleep(for: .milliseconds(50))
        #expect(screen.session.phase == .ended)

        let before = Screen(tab: "t-ended", gone: true)
        #expect(before.session.phase == .ended)
        let refused = Screen(tab: "t-ended")
        refused.session.start()
        await refused.until { $0.session.phase == .ended }
        #expect(refused.session.phase == .ended && refused.text.isEmpty, "a refusal for an ended shell is not retried")
    }

    @Test func stoppingDetachesAndStartingAgainReplays() async {
        let screen = Screen()
        screen.session.resize(cols: 52, rows: 30)
        screen.session.start()
        await screen.until { $0.session.phase == .live }
        screen.session.send(Data("top\r".utf8))
        await screen.until { $0.text.contains("52x30") }
        #expect(screen.text.contains("\u{1B}[?1049h") && screen.text.contains("52x30"), "a full-screen program draws to the size the screen gave")
        screen.session.resize(cols: 52, rows: 12)
        await screen.until { $0.text.contains("52x12") }
        #expect(screen.text.contains("52x12"))
        screen.session.stop()
        screen.text = ""
        screen.session.start()
        await screen.until { $0.text.contains("52x12") }
        #expect(screen.text.contains("\u{1B}[?1049h"), "coming back draws the full-screen program again")
        screen.session.stop()
    }

    @Test func aPastedLineEndIsTextUntilReturn() async {
        let screen = Screen()
        screen.session.start()
        await screen.until { $0.session.phase == .live }
        #expect(screen.text.contains("\u{1B}[?2004h"), "the shell asks for bracketed paste")
        screen.session.send(Data("\u{1B}[200~echo one\necho two\u{1B}[201~".utf8))
        await screen.until { $0.text.contains("echo two") }
        try? await Task.sleep(for: .milliseconds(50))
        #expect(!screen.text.contains("\r\none\r\n"), "nothing runs while the paste is only text")
        screen.session.send(Data("\r".utf8))
        await screen.until { $0.text.contains("\r\ntwo\r\n") }
        #expect(screen.text.contains("\r\none\r\n") && screen.text.contains("\r\ntwo\r\n"))
        screen.session.stop()
    }
}

/// Which cell of a terminal's output is a link.
struct TerminalLinkTests {
    @Test func onlyAnAddressThatSpellsItsSchemeIsALink() {
        let lines = ["docs  https://example.com/docs/terminal.", "file  drag.ts build.sh example.com", "(see http://localhost:1420/)"]
        #expect(TerminalLink.at(row: 0, col: 6, lines: lines, wrapped: [])?.absoluteString == "https://example.com/docs/terminal")
        #expect(TerminalLink.at(row: 0, col: 38, lines: lines, wrapped: [])?.absoluteString == "https://example.com/docs/terminal")
        #expect(TerminalLink.at(row: 0, col: 39, lines: lines, wrapped: []) == nil, "the stop after it is not the link")
        #expect(TerminalLink.at(row: 0, col: 2, lines: lines, wrapped: []) == nil)
        #expect(TerminalLink.at(row: 1, col: 8, lines: lines, wrapped: []) == nil && TerminalLink.at(row: 1, col: 24, lines: lines, wrapped: []) == nil)
        #expect(TerminalLink.at(row: 2, col: 10, lines: lines, wrapped: [])?.absoluteString == "http://localhost:1420/")
        #expect(TerminalLink.at(row: 5, col: 0, lines: lines, wrapped: []) == nil)
    }

    @Test func anAddressThatWrappedIsReadAcrossItsRows() {
        let lines = ["see https://example.c", "om/a/long/address/tha", "t/wraps", "next line"]
        let whole = "https://example.com/a/long/address/that/wraps"
        #expect(TerminalLink.at(row: 0, col: 10, lines: lines, wrapped: [0, 1])?.absoluteString == whole)
        #expect(TerminalLink.at(row: 1, col: 3, lines: lines, wrapped: [0, 1])?.absoluteString == whole)
        #expect(TerminalLink.at(row: 2, col: 6, lines: lines, wrapped: [0, 1])?.absoluteString == whole)
        #expect(TerminalLink.at(row: 3, col: 2, lines: lines, wrapped: [0, 1]) == nil)
        let edge = ["plan  file:///var/home/x/a.md", "file  drag.ts"]
        #expect(TerminalLink.at(row: 0, col: 8, lines: edge, wrapped: [])?.absoluteString == "file:///var/home/x/a.md", "a row that only ends at the edge does not run on")
    }
}
