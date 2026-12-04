import SwiftUI

/// The router's one lane as the composer sees it: Ankur's draft, whether the composer is wanted on the keyboard, and whether
/// his words are with the router. The composer writes Talk to Dadi's words through it on every tab root.
@MainActor
@Observable
final class RouterDock {
    var draft = ""
    var files: [DraftFile] = []
    /// True while the composer is wanted on the keyboard for Talk to Dadi.
    var composing = false
    /// True while this device's words are with the router.
    private(set) var sending = false
    /// Why the last send did not go, said over the composer while the draft waits there; sending again clears it.
    private(set) var sendError: String?
    private(set) var handedOff = 0

    /// Opens the composer, starting it with `words` when it is empty.
    func compose(_ words: String = "") {
        if draft.isEmpty { draft = words }
        composing = true
    }

    /// Uploads the staged files to the month's Inbox through `store`, then hands the router one link per file and the
    /// draft. `sent` runs with each message the router sent, once it is done; routing that sent nothing is a valid outcome
    /// and leaves the dock quiet. `failed` runs with the reason after the draft is back in the composer, the files
    /// with their own upload states so a retry skips those already on the box.
    func send(threads: ThreadsStore, files store: FilesStore, sent: @escaping @MainActor ([RoutedMessage]) -> Void, failed: @escaping @MainActor (String) -> Void) {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty || !files.isEmpty, !sending else { return }
        draft = ""
        composing = false
        sending = true
        sendError = nil
        Task {
            defer { sending = false }
            do {
                let paths = try await store.uploadToInbox(files) { files.setUpload($0, $1) }
                let response = try await threads.route(Inbox.message(paths: paths, typed: text))
                files.forEach { $0.discard() }
                files = []
                if !response.messages.isEmpty {
                    handedOff += 1
                    sent(response.messages)
                }
            } catch {
                draft = text
                sendError = error.localizedDescription
                failed(error.localizedDescription)
            }
        }
    }
}
