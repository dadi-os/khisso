import SwiftUI

/// FileEditPage is a text file open for editing in the file popover. It saves by itself (see ``FileEditor``) and says
/// nothing while that works. What it does say, it says at its foot, in place: the box could not be reached and the
/// words are kept here (Try again); the file changed on the box under unsaved edits (Review); a save was refused
/// because the file had moved on, when the page shows what differs between the box's version and the edits, and
/// Take theirs or Keep mine settles it; the file was removed on the box under unsaved edits (Save as new file); and,
/// for a few seconds, that a change made on the box was just read in. While the keyboard is up one glass bar holds
/// undo, redo, find and the key that puts the keyboard away; an empty file opens with it up.
struct FileEditPage: View {
    let editor: FileEditor
    /// Whether the file is code or plain text, not prose.
    let code: Bool

    @State private var handle = FileEditHandle()
    /// What differs between the box's version and the edits, once worked out for the refused save on show.
    @State private var differing: [FileDiff.Row]?
    /// Who just changed the file on the box, while the page says so.
    @State private var followed: String?
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            if editor.doc.conflict != nil {
                if let differing { FileDiffView(rows: differing) } else { ProgressView() }
            } else {
                FileEditText(editor: editor, handle: handle, code: code)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .safeAreaInset(edge: .bottom, spacing: 0) { foot }
        // A large file's comparison is worked out off the main thread, once for each refused save.
        .task(id: editor.doc.conflict?.theirs.etag) {
            differing = nil
            guard let theirs = editor.doc.conflict?.theirs.text else { return }
            let mine = editor.text
            differing = await Task.detached(priority: .userInitiated) { FileDiff.rows(old: theirs, new: mine) }.value
        }
        // An empty file, as one just made is, is there to be typed in.
        .task { if editor.text.isEmpty { handle.focus() } }
        .task(id: editor.followed) {
            guard editor.followed > 0, let by = editor.doc.followedBy else { return }
            followed = by.who
            try? await Task.sleep(for: .seconds(4))
            followed = nil
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { Task { await editor.flush() } }
        }
        .onChange(of: editor.doc.conflict != nil) { _, refused in
            if refused { handle.blur() }
        }
        .onDisappear { Task { await editor.flush() } }
    }

    @ViewBuilder
    private var foot: some View {
        VStack(spacing: 0) {
            if let conflict = editor.doc.conflict {
                said("Changed by \(conflict.change.who)") {
                    Button("Take theirs") { editor.takeTheirs() }.accessibilityIdentifier("file-take-theirs")
                    Button("Keep mine") { Task { await editor.keepMine() } }.fontWeight(.semibold).accessibilityIdentifier("file-keep-mine")
                }
            } else if let pending = editor.doc.pending {
                said("Changed by \(pending.who)") {
                    Button("Review") { Task { await editor.review() } }.fontWeight(.semibold)
                }
            } else if editor.gone, editor.doc.dirty {
                said(editor.failure.map { "Not saved. \($0)" } ?? "Removed on the box. Your edits are kept.") {
                    Button("Save as new file") { Task { await editor.saveAsNew() } }.fontWeight(.semibold).accessibilityIdentifier("file-save-as-new")
                }
            } else if let failure = editor.failure {
                said("Not saved. \(failure)") {
                    Button("Try again") { Task { await editor.flush() } }.fontWeight(.semibold)
                }
            } else if let followed {
                said("Changed by \(followed)") {}
            }
            if handle.focused, editor.doc.conflict == nil { keys }
        }
        .dadiAnimation(Motion.fast, value: handle.focused)
        .dadiAnimation(Motion.fast, value: editor.failure)
        .dadiAnimation(Motion.fast, value: editor.gone)
        .dadiAnimation(Motion.fast, value: followed)
        .dadiAnimation(Motion.fast, value: editor.doc.conflict != nil)
        .dadiAnimation(Motion.fast, value: editor.doc.pending != nil)
    }

    private func said(_ words: String, @ViewBuilder actions: () -> some View) -> some View {
        HStack(spacing: Spacing.x4) {
            Text(words).font(.subheadline).foregroundStyle(Color.ink).lineLimit(3).fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("file-edit-state")
            Spacer(minLength: Spacing.x2)
            actions().font(.subheadline).foregroundStyle(Color.sageDeep)
        }
        .padding(.horizontal, Spacing.x5)
        .padding(.vertical, Spacing.x3)
        .frame(minHeight: 44)
        .glassEffect(.regular, in: .rect(cornerRadius: Radius.card, style: .continuous))
        .padding(.horizontal, Spacing.x4)
        .padding(.bottom, Spacing.x2)
    }

    private var keys: some View {
        HStack(spacing: 0) {
            key("arrow.uturn.backward", "Undo", enabled: handle.canUndo) { handle.undo() }
            key("arrow.uturn.forward", "Redo", enabled: handle.canRedo) { handle.redo() }
            key("magnifyingglass", "Find") { handle.find() }
            Spacer(minLength: 0)
            key("keyboard.chevron.compact.down", "Hide keyboard") { handle.blur() }
        }
        .padding(.horizontal, Spacing.x1)
        .frame(height: 44)
        .glassEffect(.regular, in: .capsule)
        .padding(.horizontal, Spacing.x3)
        .padding(.bottom, Spacing.x2)
    }

    private func key(_ symbol: String, _ label: String, enabled: Bool = true, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Image(systemName: symbol)
                .font(.body.weight(.medium))
                .foregroundStyle(enabled ? Color.ink : Color.inkFaint)
                .frame(minWidth: 52, minHeight: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(label)
        .accessibilityIdentifier("file-key-\(label.lowercased().replacingOccurrences(of: " ", with: "-"))")
    }
}
