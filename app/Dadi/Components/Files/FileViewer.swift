import SwiftUI

/// A file or folder on the box in the app's own popover (the whole height, a grabber, a swipe down to close and no button
/// that closes it): a file is drawn as what it is (``FilePage``: Markdown, tables and code by the app, PDF, pictures and the
/// rest by the system's previewer), a folder lists what is in it under its path from Home and opens each entry in turn.
/// Each screen's menu shares the file, copies its link or path and, for code, chooses between wrapping and scrolling
/// sideways; a removed path says so. In pick mode, the composer's Link from box, it starts in this month's
/// Inbox (the home when there is none yet), each row has a selection circle, a file row selects rather than opens, and
/// Insert hands back what was picked, in the order it was picked. In choose mode, a move, it starts at the folder the
/// thing is in, only folders open, and Move here hands back the folder on show once that is another one.
struct FileViewer: View {
    let link: FileLink
    /// Pick mode: called with the picked files and folders when Insert is pressed.
    var pick: (([FileLink]) -> Void)?
    /// Choose mode, for a move out of `link`: called with the folder on show when Move here is pressed.
    var place: ((FileLink) -> Void)?

    @Environment(\.dismiss) private var dismiss
    @Environment(FilesStore.self) private var files
    @State private var path: [FileLink] = []
    @State private var picked: [FileLink] = []
    /// Where pick mode starts, once Nas has said whether this month's Inbox exists.
    @State private var start: FileLink?

    /// This month's Inbox when it exists, otherwise the home: where a person last put a file is where he looks first.
    static func pickStart(files: FilesStore) async -> FileLink {
        let inbox = FileLink.inboxFolder(.now)
        guard (try? await files.stat(inbox)) != nil else { return FileLink(path: FileLink.home, folder: true) }
        return FileLink(path: inbox, folder: true)
    }

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if pick == nil {
                    screen(link)
                } else if let start {
                    screen(start)
                } else {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .navigationDestination(for: FileLink.self) { next in screen(next) }
        }
        .fileLinks()
        .pagePopoverPresentation()
        .task {
            guard pick != nil, start == nil else { return }
            start = await Self.pickStart(files: files)
        }
    }

    private func screen(_ shown: FileLink) -> some View {
        FileScreen(link: shown, picked: pick == nil ? nil : $picked, open: { path.append($0) }, choosing: place != nil)
            .toolbar {
                if let place {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Move here") {
                            place(shown)
                            dismiss()
                        }
                        .disabled(!shown.folder || shown.path == link.path)
                    }
                }
                if let pick {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Insert") {
                            pick(picked)
                            dismiss()
                        }
                        .disabled(picked.isEmpty)
                        .accessibilityValue(picked.isEmpty ? "" : "\(picked.count) picked")
                    }
                }
            }
    }
}
