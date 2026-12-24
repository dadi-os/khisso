import Foundation

/// The files in the dadi home, through Nas: what a link points at, its contents, and the uploads that put a file
/// into the month's Inbox.
@MainActor
@Observable
final class FilesStore {
    private let nas: NasClient

    init(nas: NasClient) {
        self.nas = nas
    }

    /// The entry at `path`.
    func stat(_ path: String) async throws -> NasFileEntry { try await nas.stat(path) }

    /// The entries of the folder at `path`.
    func list(_ path: String) async throws -> NasFileList { try await nas.list(path) }

    /// Downloads a file to a local URL.
    func download(_ entry: NasFileEntry) async throws -> URL { try await LocalNotice.watching("files.open", "Couldn’t open \(entry.name)") { try await nas.download(entry) } }

    /// Uploads the staged `files` to the month's Inbox and returns their box paths; `report` hears each file's state.
    func uploadToInbox(_ files: [DraftFile], report: (UUID, UploadState) -> Void) async throws -> [String] {
        try await LocalNotice.watching("files.upload", "Not sent: a file didn’t upload") {
            try await Inbox.upload(files, now: .now, put: { folder, file in
                try await self.nas.upload(file.url, named: file.name, mediaType: file.mediaType, to: folder)
            }, report: report)
        }
    }
}
