import Foundation
@testable import Khisso

/// ScriptedShell plays the box's side of a terminal tab's socket for the fixture shell and the tests: one shell per
/// tab id, kept for the run, so a new attach replays what the last one saw, as Nas does. It echoes what is typed and
/// knows a few words: `echo` says its words, `links` writes addresses, `clip` copies two lines (OSC 52), `log` writes three hundred lines, `top` takes the whole screen until `q`, `drop` loses the
/// socket once (the next attach answers after a moment), `offline` loses it and refuses the next five attaches
/// (every try of one session, so Try again then answers), and `exit` ends the shell. Tab `t-ended` has ended before it is ever attached.
actor ScriptedShell {
    private static let shells = ScriptedShells()
    /// How long an attach takes after `drop`, so the reconnecting state can be seen.
    nonisolated(unsafe) static var comeback: Duration = .milliseconds(2500)

    /// The dialer the app uses in place of Nas's.
    static let dial: PtyLink.Dialer = { tab, cols, rows in
        if tab == "t-ended" { throw PtyFault.gone }
        return try await shells.shell(tab).attach(cols: cols, rows: rows)
    }

    /// Forgets every shell and lets attaches through again.
    static func reset() { shells.reset() }

    private let name: String
    /// Everything written outside a full-screen program, replayed at each attach.
    private var history: Data
    private var line = ""
    private var size = (cols: 80, rows: 24)
    private var fullScreen = false
    private var ended = false
    private var slowNext = false
    private var viewers: [UUID: AsyncThrowingStream<PtyEvent, Error>.Continuation] = [:]

    init(name: String) {
        self.name = name
        history = Self.opening(name)
    }

    /// What a shell shows when first attached: a prompt, or a dev server's output for the busy tab.
    private static func opening(_ name: String) -> Data {
        var text = "Last login: Sat Dec 26 09:12:04 on ttys003\r\n"
        if name == "t-term" {
            text += "\(prompt(name))npm run dev\r\n\r\n> thaali@0.4.0 dev\r\n> vite\r\n\r\n  \u{1B}[32m\u{1B}[1mVITE\u{1B}[22m v7.1.2\u{1B}[39m  ready in 412 ms\r\n\r\n  \u{1B}[32m➜\u{1B}[39m  \u{1B}[1mLocal\u{1B}[22m:   \u{1B}[36mhttp://localhost:1420/\u{1B}[39m\r\n  \u{1B}[2m➜  press h + enter to show help\u{1B}[22m\r\n"
            for minute in 14..<40 { text += "\u{1B}[2m9:\(minute):07 AM\u{1B}[22m \u{1B}[36m[vite]\u{1B}[39m \u{1B}[32mhmr update\u{1B}[39m /src/features/web/sidebar/drag.ts\r\n" }
        } else {
            text += prompt(name)
        }
        return Data(text.utf8)
    }

    /// What a terminal sends around pasted text once the shell has asked for it (bracketed paste).
    private static let pasteOpens: [UInt8] = [27, 91, 50, 48, 48, 126]
    private static let pasteCloses: [UInt8] = [27, 91, 50, 48, 49, 126]
    /// Inside a paste: a line end is text there, not Return.
    private var pasting = false

    /// The prompt, asking for bracketed paste as zsh does.
    private static func prompt(_ name: String) -> String { "\u{1B}[?2004h\u{1B}[32muser@box\u{1B}[39m \u{1B}[34m\(name == "t-term" ? "src" : "~")\u{1B}[39m % " }
    private var prompt: String { Self.prompt(name) }


    /// One more screen on this shell.
    func attach(cols: Int, rows: Int) async throws -> PtyLink {
        if Self.shells.refuses() { throw PtyFault.unreachable("The box did not answer.") }
        if ended { throw PtyFault.gone }
        if slowNext {
            slowNext = false
            try await Task.sleep(for: Self.comeback)
        }
        size = (cols, rows)
        let id = UUID()
        let (events, continuation) = AsyncThrowingStream<PtyEvent, Error>.makeStream()
        viewers[id] = continuation
        continuation.yield(.output(Data("\u{1B}[2J\u{1B}[H".utf8) + (fullScreen ? Data("\u{1B}[?1049h".utf8) + table() : history)))
        continuation.onTermination = { [weak self] _ in Task { await self?.detach(id) } }
        return PtyLink(
            events: events,
            send: { [weak self] bytes in await self?.typed(bytes) },
            resize: { [weak self] cols, rows in await self?.resized(cols, rows) },
            close: { continuation.finish() }
        )
    }

    private func detach(_ id: UUID) { viewers[id] = nil }

    private func write(_ text: String, kept: Bool = true) {
        let bytes = Data(text.utf8)
        if kept { history.append(bytes) }
        for viewer in viewers.values { viewer.yield(.output(bytes)) }
    }

    private func resized(_ cols: Int, _ rows: Int) {
        size = (cols, rows)
        if fullScreen { write(String(decoding: table(), as: UTF8.self), kept: false) }
    }

    private func typed(_ bytes: Data) {
        var rest = [UInt8](bytes)[...]
        while let byte = rest.first {
            if rest.starts(with: Self.pasteOpens) || rest.starts(with: Self.pasteCloses) {
                pasting = rest.starts(with: Self.pasteOpens)
                rest = rest.dropFirst(Self.pasteOpens.count)
                continue
            }
            rest = rest.dropFirst()
            if fullScreen {
                if byte == UInt8(ascii: "q") || byte == 3 {
                    fullScreen = false
                    write("\u{1B}[?1049l", kept: false)
                    write(prompt)
                }
                continue
            }
            switch byte {
            case 13, 10:
                if pasting {
                    line.append("\n")
                    write("\r\n")
                } else {
                    run()
                }
            case 127: if !line.isEmpty { line.removeLast(); write("\u{8} \u{8}") }
            case 3: line = ""; write("^C\r\n\(prompt)")
            case 12: history = Data(prompt.utf8); write("\u{1B}[2J\u{1B}[H\(prompt)\(line)", kept: false)
            case 32...126: line.append(Character(UnicodeScalar(byte))); write(String(UnicodeScalar(byte)))
            default: break
            }
        }
    }

    private func run() {
        let command = line.trimmingCharacters(in: .whitespaces)
        line = ""
        write("\r\n")
        if command.contains("\n") || command.hasPrefix("echo ") {
            for part in command.split(separator: "\n") {
                write(part.hasPrefix("echo ") ? "\(part.dropFirst(5))\r\n" : "zsh: command not found: \(part.split(separator: " ").first ?? "")\r\n")
            }
            return write(prompt)
        }
        switch command {
        case "":
            write(prompt)
        case "log":
            var text = ""
            for n in 1...300 { text += "\u{1B}[2m\(String(format: "%03d", n))\u{1B}[22m  \(n % 25 == 0 ? "\u{1B}[33mwarn\u{1B}[39m " : "\u{1B}[32minfo\u{1B}[39m ") request \(1000 + n) served in \(3 + n % 17) ms\r\n" }
            write(text + prompt)
        case "links":
            write("docs  https://example.com/docs/terminal\r\nlong  https://example.com/a/long/address/that/runs/past/the/edge/of/a/narrow/screen.\r\nplan  file:///var/home/ankur/Documents/gym%20plan.md\r\nfile  drag.ts build.sh\r\n" + prompt)
        case "clip":
            write("\u{1B}]52;c;\(Data("echo one\necho two".utf8).base64EncodedString())\u{7}", kept: false)
            write(prompt)
        case "top":
            fullScreen = true
            write("\u{1B}[?1049h" + String(decoding: table(), as: UTF8.self), kept: false)
        case "drop":
            write(prompt)
            slowNext = true
            let lost = viewers
            viewers = [:]
            for viewer in lost.values { viewer.finish(throwing: PtyFault.unreachable("The connection closed.")) }
        case "offline":
            write(prompt)
            Self.shells.refuse(next: 1 + TerminalSession.pauses.count)
            let lost = viewers
            viewers = [:]
            for viewer in lost.values { viewer.finish(throwing: PtyFault.unreachable("The box did not answer.")) }
        case "exit":
            ended = true
            write("[Process completed]\r\n")
            for viewer in viewers.values {
                viewer.yield(.ended)
                viewer.finish()
            }
            viewers = [:]
        default:
            write("zsh: command not found: \(command.split(separator: " ").first ?? "")\r\n\(prompt)")
        }
    }

    /// A full-screen program's picture, drawn to the screen's own size: a bar across the top, rows to the foot and a
    /// last line that names the size, so a shot shows whether the whole screen was taken.
    private func table() -> Data {
        var text = "\u{1B}[2J\u{1B}[H\u{1B}[7m" + " top - 09:41:07 up 12 days  load 0.42".padding(toLength: size.cols, withPad: " ", startingAt: 0) + "\u{1B}[0m\r\n"
        text += "\u{1B}[1m" + "  PID  %CPU  %MEM  COMMAND".padding(toLength: size.cols, withPad: " ", startingAt: 0) + "\u{1B}[0m\r\n"
        let names = ["node", "postgres", "caddy", "tmux", "zsh", "chromium", "sshd", "systemd", "nas", "hath", "yaad", "ghar"]
        for row in 0..<max(0, size.rows - 3) {
            let entry = String(format: "%5d  %4.1f  %4.1f  %@", 400 + row * 37, max(0.1, 18.4 - Double(row) * 1.3), 6.2 - Double(row % 6), names[row % names.count])
            text += (row == 0 ? "\u{1B}[32m" : "") + String(entry.prefix(size.cols)) + (row == 0 ? "\u{1B}[39m" : "") + "\r\n"
        }
        text += "\u{1B}[7m" + " q quit   \(size.cols)x\(size.rows)".padding(toLength: size.cols, withPad: " ", startingAt: 0) + "\u{1B}[0m"
        return Data(text.utf8)
    }
}

/// The shells by tab id, and whether the scripted box answers, behind a lock so the dialer can be called from anywhere.
final class ScriptedShells: @unchecked Sendable {
    private let lock = NSLock()
    private var shells: [String: ScriptedShell] = [:]
    private var refusals = 0

    /// Refuses the next `count` attaches.
    func refuse(next count: Int) { lock.withLock { refusals = count } }
    /// Whether this attach is refused, counting it.
    func refuses() -> Bool { lock.withLock { if refusals > 0 { refusals -= 1; return true }; return false } }
    func reset() { lock.withLock { (shells, refusals) = ([:], 0) } }

    func shell(_ tab: String) -> ScriptedShell {
        lock.withLock {
            if let shell = shells[tab] { return shell }
            let shell = ScriptedShell(name: tab)
            shells[tab] = shell
            return shell
        }
    }
}
