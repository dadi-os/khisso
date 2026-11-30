import MarkdownView
import SwiftUI

extension View {
    /// Makes the `box://` links below open in a `FileViewer` sheet.
    func boxLinks() -> some View {
        modifier(BoxLinks())
    }
}

private struct BoxLinks: ViewModifier {
    @State private var opened: BoxLink?

    func body(content: Content) -> some View {
        content
            .environment(\.openURL, OpenURLAction { url in
                guard let link = BoxLink(href: url.absoluteString) else { return .systemAction }
                opened = link
                return .handled
            })
            .sheet(item: $opened) { FileViewer(link: $0) }
    }
}

/// Whether a linked file is still on the box, asked of Nas once a minute per path.
@MainActor
enum BoxFiles {
    private static var checks: [String: (at: Date, gone: Bool)] = [:]
    private static let fresh: TimeInterval = 60

    /// Whether `error` from Nas's stat says the path no longer exists.
    nonisolated static func isGone(_ error: Error) -> Bool {
        (error as? ServiceError)?.status == 404
    }

    /// True only when Nas answers that `path` is gone. Any other failure leaves the link as it is: the file may still be
    /// there, and the viewer shows the failure when it is opened.
    static func gone(_ path: String, files: FilesStore) async -> Bool {
        if let check = checks[path], Date.now.timeIntervalSince(check.at) < fresh { return check.gone }
        do {
            _ = try await files.stat(path)
            checks[path] = (.now, false)
            return false
        } catch where isGone(error) {
            checks[path] = (.now, true)
            return true
        } catch {
            return false
        }
    }
}

/// The copy actions every box link offers wherever it is held: its `box://` link and its path on the box.
struct BoxLinkCopies: View {
    let link: BoxLink

    var body: some View {
        Button { UIPasteboard.general.string = link.href } label: { Label("Copy link", systemImage: "link") }
        Button { UIPasteboard.general.string = link.path } label: { Label("Copy path", systemImage: "doc.on.doc") }
    }
}

/// A `box://` link in a message, drawn as thaali draws it and as a web link reads: the file's type icon before its name, in
/// the link's ink, with no chip. A press opens it in the file viewer; holding offers Open and the copies. When Nas says the
/// file is gone, the name is struck through and followed by "File removed".
struct FileLink<Words: View>: View {
    let link: BoxLink
    /// The link's colour: dadi's link ink in an agent's text, the bubble's sage in Ankur's.
    var ink: Color = .linkInk
    @ViewBuilder let label: Words

    @Environment(\.openURL) private var openURL
    @Environment(FilesStore.self) private var files: FilesStore?
    @State private var gone = false

    var body: some View {
        Button(action: open) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.x1) {
                Image(systemName: FileSymbol.of(path: link.path, folder: link.folder)).font(.footnote).imageScale(.medium)
                label.strikethrough(gone).opacity(gone ? 0.7 : 1).lineLimit(2).truncationMode(.middle)
                if gone {
                    Text("File removed").font(.caption).foregroundStyle(.inkMuted)
                }
            }
            .foregroundStyle(ink)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .contentShape(.contextMenuPreview, .rect(cornerRadius: Radius.chip, style: .continuous))
        .contextMenu {
            Button(action: open) { Label("Open", systemImage: "arrow.up.forward.app") }
            BoxLinkCopies(link: link)
        }
        .task(id: link.path) {
            guard let files else { return }
            gone = await BoxFiles.gone(link.path, files: files)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(gone ? "\(link.name), removed" : link.name)
        .accessibilityHint(link.folder ? "Opens the folder" : "Opens the file")
        .accessibilityAddTraits(.isLink)
    }

    private func open() {
        guard let url = URL(string: link.href) else { return }
        openURL(url)
    }
}

/// Draws a Markdown link to the box as a `FileLink`.
struct BoxLinkRenderer: MarkdownLinkRenderer {
    func makeBody(configuration: MarkdownLinkRendererConfiguration) -> some View {
        BoxLinkView(configuration: configuration)
    }
}

/// A box link in an agent's Markdown; a target that is not a box path is its text.
private struct BoxLinkView: View {
    let configuration: MarkdownLinkRendererConfiguration

    var body: some View {
        if let link = BoxLink(href: configuration.url.absoluteString) {
            FileLink(link: link) { configuration.label }
        } else {
            configuration.label
        }
    }
}
