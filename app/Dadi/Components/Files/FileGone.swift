import SwiftUI

/// FileGone is the page of a path that is no longer on the box: its name struck through and "File removed". When words
/// typed here were never saved to it (the file was moved, renamed or trashed first) it says they are kept, and offers
/// to write them there as a new file, or to give them up.
struct FileGone: View {
    let link: FileLink
    /// Reads the path again, after the words were saved or given up.
    let reload: () async -> Void

    @Environment(FilesStore.self) private var files
    /// Whether unsaved words of the file are kept on the phone.
    @State private var kept = false
    /// Why the words could not be saved, until the next try.
    @State private var fault: String?

    var body: some View {
        ContentUnavailableView {
            Label { Text(link.name).strikethrough() } icon: { Image(systemName: "questionmark.folder") }
        } description: {
            Text(fault ?? (link.folder ? "Folder removed" : kept ? "File removed. Your unsaved edits are kept on this phone." : "File removed"))
        } actions: {
            if kept {
                Button { Task { await save() } } label: { Text("Save as a new file").fontWeight(.medium) }
                    .buttonStyle(.glass).controlSize(.large)
                    .accessibilityIdentifier("file-gone-save")
                Button("Discard edits", role: .destructive) {
                    files.discardDraft(link.path)
                    kept = false
                    Task { await reload() }
                }
                .accessibilityIdentifier("file-gone-discard")
            }
        }
        .task { kept = !link.folder && files.hasDraft(link.path) }
    }

    private func save() async {
        fault = nil
        do {
            try await files.saveDraftAsNew(link.path)
        } catch {
            fault = LinkFault.isUnreachable(error) ? "Can’t reach the box. Your edits are still kept." : error.localizedDescription
        }
        await reload()
    }
}
