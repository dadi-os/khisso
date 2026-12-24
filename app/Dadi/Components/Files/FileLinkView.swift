import MarkdownView
import SwiftUI

extension View {
    /// Makes the `file://` links below open in a `FileViewer` sheet, the `tab://` links in the browser's popover at that tab, and the `agent://` links on that agent's page.
    func fileLinks() -> some View {
        modifier(FileLinks())
    }
}

extension EnvironmentValues {
    /// Draws the browser's popover at the tab a `tab://` link named. The app's shell provides it, since the popover is the
    /// browser's own view.
    @Entry var tabPopover: (@MainActor (WebStore, TabTarget) -> AnyView)? = nil
}

private struct FileLinks: ViewModifier {
    @Environment(\.tabPopover) private var tabPopover
    @Environment(\.openAgent) private var openAgent
    @State private var opened: FileLink?
    @State private var tab: TabTarget?
    @Environment(WebStore.self) private var web: WebStore?

    func body(content: Content) -> some View {
        content
            .environment(\.openURL, OpenURLAction { url in
                if let link = TabLink(href: url.absoluteString) {
                    guard let web, let tree = web.tree, let area = TabLink.area(of: link.id, in: tree) else { return .handled }
                    tab = TabTarget(id: link.id, area: area)
                    return .handled
                }
                if let link = AgentLink(href: url.absoluteString) {
                    openAgent?(link.id)
                    return .handled
                }
                guard let link = FileLink(href: url.absoluteString) else { return .systemAction }
                opened = link
                return .handled
            })
            .sheet(item: $opened) { FileViewer(link: $0) }
            .sheet(item: $tab) { target in
                if let web, let tabPopover { tabPopover(web, target) }
            }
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

/// The copy actions every box link offers wherever it is held or its More menu opens: its `file://` link and its path on
/// the box.
struct FileLinkCopies: View {
    let link: FileLink

    /// The copies as hold menu lines.
    static func items(_ link: FileLink) -> [HoldItem] {
        [
            HoldItem(title: "Copy link", symbol: "link") { UIPasteboard.general.string = link.href; Health.shared.say("Copied") },
            HoldItem(title: "Copy path", symbol: "doc.on.doc") { UIPasteboard.general.string = link.path; Health.shared.say("Copied") },
        ]
    }

    var body: some View {
        ForEach(Self.items(link)) { item in
            Button(item.title, systemImage: item.symbol ?? "doc.on.doc") { item.perform?() }
        }
    }
}

/// A `file://` link in a message, drawn as thaali draws it and as a web link reads: the file's type icon before its name, in
/// the link's ink, with no chip. A press opens it in the file viewer; holding offers Open and the copies. When Nas says the
/// file is gone, the name is struck through and followed by "File removed".
struct FileLinkView<Words: View>: View {
    let link: FileLink
    /// The link's colour: dadi's link ink in an agent's text, the bubble's sage in Ankur's.
    var ink: Color = .linkInk
    @ViewBuilder let label: Words

    @Environment(\.openURL) private var openURL
    @Environment(FilesStore.self) private var files: FilesStore?
    @State private var gone = false

    var body: some View {
        HoldCell(action: open, corner: Radius.chip, hugs: true, menu: [[HoldItem(title: "Open", symbol: "arrow.up.forward.app", perform: open)], FileLinkCopies.items(link)]) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.x1) {
                Image(systemName: FileSymbol.of(path: link.path, folder: link.folder)).font(.footnote).imageScale(.medium)
                label.strikethrough(gone).opacity(gone ? 0.7 : 1).lineLimit(2).truncationMode(.middle)
                if gone {
                    Text("File removed").font(.caption).foregroundStyle(.inkMuted)
                }
            }
            .foregroundStyle(ink)
            .contentShape(.rect)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(gone ? "\(link.name), removed" : link.name)
            .accessibilityHint(link.folder ? "Opens the folder" : "Opens the file")
            .accessibilityAddTraits(.isLink)
        }
        .task(id: link.path) {
            guard let files else { return }
            gone = await BoxFiles.gone(link.path, files: files)
        }
    }

    private func open() {
        guard let url = URL(string: link.href) else { return }
        openURL(url)
    }
}

/// Draws a Markdown link to the box as a `FileLinkView`.
struct FileLinkRenderer: MarkdownLinkRenderer {
    func makeBody(configuration: MarkdownLinkRendererConfiguration) -> some View {
        FileLinkMarkdownView(configuration: configuration)
    }
}

/// A box link in an agent's Markdown; a target that is not a box path is its text.
private struct FileLinkMarkdownView: View {
    let configuration: MarkdownLinkRendererConfiguration

    var body: some View {
        if let link = FileLink(href: configuration.url.absoluteString) {
            FileLinkView(link: link) { configuration.label }
        } else {
            configuration.label
        }
    }
}
