import Foundation
import UniformTypeIdentifiers

/// The SF Symbol for a file or folder on the box by its type, the one table every link, row and picker draws from.
enum FileSymbol {
    /// The symbol for `path`, read from its extension; a folder is a folder whatever its name.
    static func of(path: String, folder: Bool) -> String {
        if folder { return "folder" }
        guard let type = UTType(filenameExtension: URL(filePath: path).pathExtension) else { return "doc" }
        if type.conforms(to: .image) { return "photo" }
        if type.conforms(to: .movie) { return "film" }
        if type.conforms(to: .audio) { return "waveform" }
        if type.conforms(to: .pdf) { return "doc.richtext" }
        if type.conforms(to: .spreadsheet) { return "tablecells" }
        if type.conforms(to: .presentation) { return "rectangle.on.rectangle" }
        if type.conforms(to: .archive) { return "doc.zipper" }
        if type.conforms(to: .sourceCode) || type.conforms(to: .script) { return "chevron.left.forwardslash.chevron.right" }
        if type.conforms(to: .text) { return "doc.text" }
        return "doc"
    }

    /// The symbol for an entry of a folder's listing.
    static func of(_ entry: NasFileEntry) -> String {
        entry.kind == .symlink ? "link" : of(path: entry.path, folder: entry.kind == .folder)
    }
}
