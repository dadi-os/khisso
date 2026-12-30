import SwiftTerm
import SwiftUI

/// A key the key row sends that the system keyboard does not have.
enum TerminalKey {
    case escape, tab, up, down, left, right
}

/// TerminalHandle is how what stands around a ``TerminalScreen`` reaches it: the shell's bytes go in through `feed`,
/// the key row's keys through `press`, and it says whether the keyboard is up and whether Ctrl is held for the next
/// key. Bytes fed before the screen exists wait for it.
@MainActor
@Observable
final class TerminalHandle {
    /// Whether the terminal has the keyboard.
    fileprivate(set) var focused = false
    /// Whether Ctrl is held for the next key typed.
    fileprivate(set) var control = false
    /// Whether anything was ever drawn.
    private(set) var drawn = false
    @ObservationIgnored fileprivate weak var pane: TerminalPane?
    @ObservationIgnored private var waiting = Data()

    /// Draws what the shell wrote.
    func feed(_ bytes: Data) {
        if !drawn { drawn = true }
        guard let pane else { return waiting.append(bytes) }
        pane.feed(byteArray: [UInt8](bytes)[...])
    }

    /// Sends a key of the key row; the arrows follow the mode a full-screen program asked for.
    func press(_ key: TerminalKey) {
        guard let pane else { return }
        switch key {
        case .escape: pane.send([0x1B])
        case .tab: pane.send([0x09])
        case .up: pane.send(arrow("A"))
        case .down: pane.send(arrow("B"))
        case .right: pane.send(arrow("C"))
        case .left: pane.send(arrow("D"))
        }
    }

    /// An arrow key's bytes, in the form a full-screen program asked for (application cursor keys) or the plain one.
    private func arrow(_ letter: Character) -> [UInt8] {
        [0x1B, pane?.getTerminal().applicationCursor == true ? UInt8(ascii: "O") : UInt8(ascii: "["), letter.asciiValue ?? 0]
    }

    /// Holds or lets go of Ctrl for the next key typed.
    func toggleControl() {
        guard let pane else { return }
        pane.controlModifier.toggle()
        control = pane.controlModifier
    }

    /// Types what the pasteboard holds.
    func paste() { pane?.paste(nil) }
    /// Brings the keyboard up.
    func focus() { _ = pane?.becomeFirstResponder() }
    /// Puts the keyboard away.
    func blur() { _ = pane?.resignFirstResponder() }

    /// Takes the screen, and draws what waited for it.
    fileprivate func take(_ pane: TerminalPane) {
        self.pane = pane
        guard !waiting.isEmpty else { return }
        pane.feed(byteArray: [UInt8](waiting)[...])
        waiting = Data()
    }
}

/// SwiftTerm's view, telling the handle when it takes and gives up the keyboard, and opening the link under a tap
/// (SwiftTerm reports link taps on the Mac only). A tap anywhere else stays SwiftTerm's.
final class TerminalPane: TerminalView {
    /// Whether the pane has the keyboard now.
    var focusChanged: (Bool) -> Void = { _ in }
    /// A link in the output was tapped.
    var linkTapped: (URL) -> Void = { _ in }
    private lazy var linkTap = UITapGestureRecognizer(target: self, action: #selector(openLink))

    /// Starts hearing taps on links, ahead of SwiftTerm's own taps.
    func watchLinks() {
        for other in gestureRecognizers ?? [] where other is UITapGestureRecognizer { other.require(toFail: linkTap) }
        addGestureRecognizer(linkTap)
    }

    override func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
        recognizer === linkTap ? link(at: recognizer.location(in: self)) != nil : super.gestureRecognizerShouldBegin(recognizer)
    }

    @objc private func openLink() {
        if let url = link(at: linkTap.location(in: self)) { linkTapped(url) }
    }

    /// The height of one row, as SwiftTerm measures it.
    private var rowHeight: CGFloat { ceil(font.ascender - font.descender + font.leading) }

    /// SwiftTerm scrolls to whole rows from the top, so when the pane is not a whole number of rows tall its resting
    /// place lies a few points past the scroll view's end; the scroll view then takes the next touch to settle itself,
    /// and a tap for the keyboard is lost. The spare points become room at the foot, which makes that place a real one.
    override func layoutSubviews() {
        super.layoutSubviews()
        let spare = rowHeight > 0 ? bounds.height.truncatingRemainder(dividingBy: rowHeight) : 0
        if abs(contentInset.bottom - spare) > 0.01 { contentInset.bottom = spare }
    }

    /// The link drawn at `point`, which counts from the top of the scrollback as the scroll view's content does.
    private func link(at point: CGPoint) -> URL? {
        let terminal = getTerminal()
        let height = rowHeight
        let width = "W".size(withAttributes: [.font: font]).width
        guard height > 0, width > 0 else { return nil }
        let top = terminal.buffer.yDisp
        let lines = (0..<terminal.rows).map { terminal.getLine(row: $0)?.translateToString(trimRight: true) ?? "" }
        // SwiftTerm does not say which rows wrapped, but the text it hands a copy has a line end only where one was.
        let wrapped = Set((0..<terminal.rows - 1).filter { row in
            !lines[row].isEmpty && !terminal.getText(start: Position(col: 0, row: top + row), end: Position(col: 1, row: top + row + 1)).contains("\n")
        })
        return TerminalLink.at(row: Int(point.y / height) - top, col: Int(point.x / width), lines: lines, wrapped: wrapped)
    }

    override func becomeFirstResponder() -> Bool {
        let became = super.becomeFirstResponder()
        if became { focusChanged(true) }
        return became
    }

    override func resignFirstResponder() -> Bool {
        let resigned = super.resignFirstResponder()
        if resigned { focusChanged(false) }
        return resigned
    }
}

/// TerminalScreen draws a shell: SwiftTerm's terminal view (MIT, the one the spec names) in the app's ink on its bone
/// ground (a real colour, so reverse video has something to reverse), in a monospaced face that follows the text size, with five thousand lines kept to scroll back through and a cursor that does not blink. A
/// finger scrolls, a hold selects with the system's Copy, a tap brings the keyboard and a tap on a link opens it by the link handler around the screen.
/// SwiftTerm's own key bar is left out: the key row is the app's. What is typed, and the size in cells whenever it
/// changes, go out through the closures; the shell's bytes come in through the ``TerminalHandle``.
struct TerminalScreen: UIViewRepresentable {
    let handle: TerminalHandle
    /// What was typed, as bytes for the shell.
    let typed: (Data) -> Void
    /// The screen is now this many cells across and down.
    let sized: (_ cols: Int, _ rows: Int) -> Void
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.colorScheme) private var scheme
    /// The app's link handler, when the screen stands under one.
    @Environment(\.openURL) private var openURL

    /// The terminal's face at the current text size.
    static func font() -> UIFont {
        UIFontMetrics(forTextStyle: .footnote).scaledFont(for: .monospacedSystemFont(ofSize: 12, weight: .regular), maximumPointSize: 20)
    }

    /// The sixteen ANSI colours, chosen to read on the popover's ground in each appearance: the usual hues, darker on
    /// the light ground and lighter on the dark, with "black" and "white" as the two ends of the app's ink.
    static func palette(dark: Bool) -> [SwiftTerm.Color] {
        let light: [UInt32] = [0x1F2420, 0xB3261E, 0x2E7D32, 0x8A6D00, 0x1F5FBF, 0x8E3A9D, 0x00727A, 0x5C635D,
                               0x454B46, 0xC62828, 0x1B6E20, 0x7A5F00, 0x174EA6, 0x7B2D8B, 0x00636A, 0x2B302C]
        let night: [UInt32] = [0x9AA39B, 0xF28B82, 0x81C995, 0xFDD663, 0x8AB4F8, 0xD7AEFB, 0x78D9EC, 0xE4E8E2,
                               0xB4BCB5, 0xF6AEA9, 0xA8DAB5, 0xFDE293, 0xAECBFA, 0xE4C6FC, 0xA1E4F2, 0xF4F6F2]
        return (dark ? night : light).map { hex in
            SwiftTerm.Color(red: UInt16((hex >> 16) & 0xFF) * 257, green: UInt16((hex >> 8) & 0xFF) * 257, blue: UInt16(hex & 0xFF) * 257)
        }
    }

    /// The lines kept to scroll back through; the box replays two thousand at each attach.
    static let scrollback = 5000

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> TerminalPane {
        let pane = TerminalPane(frame: .zero, font: Self.font())
        pane.getTerminal().changeHistorySize(Self.scrollback)
        pane.getTerminal().setCursorStyle(.steadyBlock)
        pane.terminalDelegate = context.coordinator
        pane.inputAccessoryView = nil
        pane.backgroundColor = .bone
        pane.nativeBackgroundColor = .bone
        pane.nativeForegroundColor = .ink
        pane.caretColor = .sageDeep
        pane.keyboardDismissMode = .interactive
        pane.accessibilityIdentifier = "terminal-screen"
        pane.focusChanged = { [handle] focused in
            handle.focused = focused
            if !focused { handle.control = false }
        }
        pane.linkTapped = { [coordinator = context.coordinator] in coordinator.screen.openURL($0) }
        pane.watchLinks()
        handle.take(pane)
        return pane
    }

    func updateUIView(_ pane: TerminalPane, context: Context) {
        context.coordinator.screen = self
        let font = Self.font()
        if pane.font.pointSize != font.pointSize { pane.font = font }
        if context.coordinator.scheme != scheme {
            context.coordinator.scheme = scheme
            pane.installColors(Self.palette(dark: scheme == .dark))
        }
    }

    /// SwiftTerm's delegate: what is typed and the size go out; the rest is not the app's business.
    @MainActor
    final class Coordinator: NSObject, @preconcurrency TerminalViewDelegate {
        var screen: TerminalScreen
        /// The appearance the palette was last made for.
        var scheme: ColorScheme?

        init(_ screen: TerminalScreen) { self.screen = screen }

        /// What was typed, with Ctrl let go once it has been used.
        func send(source: TerminalView, data: ArraySlice<UInt8>) {
            screen.typed(Data(data))
            if screen.handle.control != source.controlModifier { screen.handle.control = source.controlModifier }
        }

        /// The size in cells changed.
        func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) { screen.sized(newCols, newRows) }

        /// Never called on the phone: SwiftTerm reports link taps on the Mac only, so ``TerminalPane`` finds them.
        func requestOpenLink(source: TerminalView, link: String, params: [String: String]) {}

        /// A program asked to copy (OSC 52).
        func clipboardCopy(source: TerminalView, content: Data) {
            UIPasteboard.general.string = String(decoding: content, as: UTF8.self)
        }

        /// Not used: the tab is named from the tree.
        func setTerminalTitle(source: TerminalView, title: String) {}
        /// Not used: the tree says where the shell is.
        func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}
        /// Not used.
        func scrolled(source: TerminalView, position: Double) {}
        /// Not used.
        func bell(source: TerminalView) {}
        /// Not used.
        func iTermContent(source: TerminalView, content: ArraySlice<UInt8>) {}
        /// Not used.
        func rangeChanged(source: TerminalView, startY: Int, endY: Int) {}
    }
}
