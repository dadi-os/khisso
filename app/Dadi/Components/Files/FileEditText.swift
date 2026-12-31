import SwiftUI
import UIKit

/// FileEditHandle is how what stands around a ``FileEditText`` reaches it: undo, redo, the system's find and replace,
/// and the keyboard. It says whether the text has the keyboard and whether there is anything to undo or redo.
@MainActor
@Observable
final class FileEditHandle {
    /// Whether the text has the keyboard.
    fileprivate(set) var focused = false
    fileprivate(set) var canUndo = false
    fileprivate(set) var canRedo = false
    @ObservationIgnored fileprivate weak var view: UITextView?

    /// Takes the last edit back.
    func undo() {
        view?.undoManager?.undo()
        refresh()
    }

    /// Makes the edit just taken back again.
    func redo() {
        view?.undoManager?.redo()
        refresh()
    }

    /// Opens the system's find bar over the keyboard, with replace.
    func find() { view?.findInteraction?.presentFindNavigator(showingReplace: false) }
    /// Brings the keyboard up.
    func focus() { view?.becomeFirstResponder() }
    /// Puts the keyboard away.
    func blur() { view?.resignFirstResponder() }

    fileprivate func refresh() {
        let (undo, redo) = (view?.undoManager?.canUndo == true, view?.undoManager?.canRedo == true)
        if undo != canUndo { canUndo = undo }
        if redo != canRedo { canRedo = redo }
    }
}

/// FileEditText is a text file's words open for editing: the system's text view, so the cursor, selection, undo by
/// shake, find and replace and the way the cursor stays above the keyboard are the phone's own. Code and other plain
/// text are set in the monospaced face with autocorrection, capitals, smart quotes and dashes and spelling all off, so
/// what is typed is what is saved; Markdown, edited as its source, keeps the phone's help with words but never smart
/// quotes or dashes, which would change its marks. Each change goes to the ``FileEditor``, and words the editor
/// replaces from outside (a followed change, the box's version taken) are taken in.
struct FileEditText: UIViewRepresentable {
    let editor: FileEditor
    let handle: FileEditHandle
    /// Whether the file is code or plain text, not prose.
    let code: Bool

    /// The face a file is edited in at the current text size.
    static func font(code: Bool) -> UIFont {
        code ? UIFontMetrics(forTextStyle: .callout).scaledFont(for: .monospacedSystemFont(ofSize: 15, weight: .regular)) : .preferredFont(forTextStyle: .body)
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.delegate = context.coordinator
        view.text = editor.text
        view.font = Self.font(code: code)
        view.adjustsFontForContentSizeCategory = true
        view.textColor = .ink
        view.tintColor = .sageDeep
        view.backgroundColor = .clear
        view.textContainerInset = UIEdgeInsets(top: Spacing.x3, left: Spacing.x3, bottom: Spacing.x8, right: Spacing.x3)
        view.alwaysBounceVertical = true
        view.keyboardDismissMode = .interactive
        view.isFindInteractionEnabled = true
        view.smartQuotesType = .no
        view.smartDashesType = .no
        view.smartInsertDeleteType = .no
        if code {
            view.autocorrectionType = .no
            view.autocapitalizationType = .none
            view.spellCheckingType = .no
            view.inlinePredictionType = .no
        }
        view.accessibilityIdentifier = "file-edit-text"
        context.coordinator.replaced = editor.replaced
        handle.view = view
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        context.coordinator.text = self
        guard context.coordinator.replaced != editor.replaced else { return }
        context.coordinator.replaced = editor.replaced
        let at = view.selectedRange
        view.text = editor.text
        view.selectedRange = NSRange(location: min(at.location, (view.text as NSString).length), length: 0)
        view.undoManager?.removeAllActions()
        handle.refresh()
    }

    /// The text view's delegate: each change goes to the editor.
    @MainActor
    final class Coordinator: NSObject, UITextViewDelegate {
        var text: FileEditText
        /// The editor's replacement count the view last took in.
        var replaced = 0

        init(_ text: FileEditText) { self.text = text }

        /// The words changed.
        func textViewDidChange(_ view: UITextView) {
            text.editor.edited(view.text)
            text.handle.refresh()
        }

        /// The text took the keyboard.
        func textViewDidBeginEditing(_ view: UITextView) { text.handle.focused = true }
        /// The text gave the keyboard up.
        func textViewDidEndEditing(_ view: UITextView) { text.handle.focused = false }
    }
}
