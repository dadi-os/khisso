import QuickLook
import SwiftUI

/// A file or folder on the box in a sheet: a file opens in QuickLook (PDF, images, text, office documents and more), a
/// folder lists what is in it under its path from Home and opens each entry in turn. Each screen's menu shares the file and
/// copies its link or path; a removed path says so. In pick mode, the composer's Link from box, it starts in this month's
/// Inbox (the home when there is none yet), each row has a selection circle, a file row selects rather than opens, and
/// Insert hands back what was picked, in the order it was picked.
struct FileViewer: View {
    let link: FileLink
    /// Pick mode: called with the picked files and folders when Insert is pressed.
    var pick: (([FileLink]) -> Void)?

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
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity).background(.bone)
                }
            }
            .navigationDestination(for: FileLink.self) { next in screen(next) }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel(pick == nil ? "Close" : "Cancel")
                }
            }
        }
        .task {
            guard pick != nil, start == nil else { return }
            start = await Self.pickStart(files: files)
        }
    }

    private func screen(_ shown: FileLink) -> some View {
        FileScreen(link: shown, picked: pick == nil ? nil : $picked, open: { path.append($0) })
            .toolbar {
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

private struct FileScreen: View {
    let link: FileLink
    /// Pick mode's selection; nil when the viewer is only showing.
    let picked: Binding<[FileLink]>?
    /// Shows another file or folder of the box on top of this one.
    let open: (FileLink) -> Void

    @Environment(FilesStore.self) private var files

    private enum Content {
        case loading
        case gone
        case failed(String)
        case file(URL)
        case folder([NasFileEntry])
    }

    @State private var content = Content.loading

    var body: some View {
        Group {
            switch content {
            case .loading:
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            case .gone:
                ContentUnavailableView {
                    Label { Text(link.name).strikethrough() } icon: { Image(systemName: "questionmark.folder") }
                } description: {
                    Text(link.folder ? "Folder removed" : "File removed")
                }
            case .failed(let message):
                ContentUnavailableView {
                    Label("Could not open \(link.name)", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(message)
                } actions: {
                    Button("Try again") { Task { await load() } }
                }
            case .file(let url):
                QuickLookPreview(url: url).ignoresSafeArea(edges: .bottom)
            case .folder(let entries):
                VStack(spacing: 0) {
                    Breadcrumb(steps: steps, label: "Folder path")
                        .padding(.horizontal, Spacing.x4)
                    if entries.isEmpty {
                        ContentUnavailableView("Empty folder", systemImage: "folder").frame(maxHeight: .infinity)
                    } else {
                        List(entries) { entry in row(entry) }
                            .scrollContentBackground(.hidden)
                            // Each row is its HoldCell's height, so the held card is the whole row.
                            .environment(\.defaultMinListRowHeight, 0)
                    }
                }
            }
        }
        .background(.bone)
        .navigationTitle(link.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if picked == nil {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if case .file(let url) = content {
                        ShareLink(item: url)
                    }
                    Menu {
                        FileLinkCopies(link: link)
                    } label: {
                        Label("More", systemImage: "ellipsis")
                    }
                }
            }
        }
        .task { await load() }
    }

    /// The folders from the box home down to this one; each opens its own listing.
    private var steps: [BreadcrumbStep] {
        let trail = FileLink.trail(of: link.path)
        return trail.enumerated().map { index, folder in
            let first = index == 0
            return BreadcrumbStep(id: folder.path, label: first ? "Home" : folder.name, icon: first ? "house" : "folder", action: { open(folder) })
        }
    }

    @ViewBuilder
    private func row(_ entry: NasFileEntry) -> some View {
        let target = FileLink(path: entry.path, folder: entry.kind == .folder)
        let menu = entry.kind == .symlink ? [] : [[HoldItem(title: "Open", symbol: "arrow.up.forward.app") { open(target) }], FileLinkCopies.items(target)]
        HoldCell(corner: Radius.control, menu: menu) {
        HStack(spacing: Spacing.x3) {
            if let picked, entry.kind != .symlink {
                let chosen = picked.wrappedValue.contains(target)
                Button { toggle(target, in: picked) } label: {
                    Image(systemName: chosen ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(chosen ? Color.sageDeep : Color.inkMuted)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(entry.name)
                .accessibilityValue(chosen ? "Picked" : "Not picked")
            }
            Button {
                if let picked, entry.kind == .file { toggle(target, in: picked) } else { open(target) }
            } label: {
                HStack {
                    Image(systemName: FileSymbol.of(entry)).foregroundStyle(.sageDeep).frame(minWidth: 24)
                    Text(entry.name).foregroundStyle(.ink).lineLimit(1).truncationMode(.middle)
                    Spacer()
                    if entry.kind == .file {
                        Text(ByteCountFormatter.string(fromByteCount: entry.size, countStyle: .file)).font(.caption).foregroundStyle(.inkMuted)
                    } else if entry.kind == .folder {
                        Image(systemName: "chevron.forward").font(.footnote.weight(.semibold)).foregroundStyle(.inkMuted)
                    }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.borderless)
            .disabled(entry.kind == .symlink)
        }
        .frame(minHeight: 44)
        .padding(.horizontal, Spacing.x4)
        .opacity(entry.kind == .symlink ? 0.5 : 1)
        }
        .listRowInsets(EdgeInsets())
    }

    private func toggle(_ target: FileLink, in picked: Binding<[FileLink]>) {
        if let index = picked.wrappedValue.firstIndex(of: target) {
            picked.wrappedValue.remove(at: index)
        } else {
            picked.wrappedValue.append(target)
        }
    }

    private func load() async {
        content = .loading
        do {
            let entry = try await files.stat(link.path)
            content = entry.kind == .folder ? .folder(try await files.list(entry.path).entries) : .file(try await files.download(entry))
        } catch is CancellationError {
            return
        } catch where BoxFiles.isGone(error) {
            content = .gone
        } catch {
            content = .failed(error.localizedDescription)
        }
    }
}

/// QuickLook's own preview of one file, filling its space.
private struct QuickLookPreview: UIViewControllerRepresentable {
    let url: URL

    func makeCoordinator() -> Source { Source(url: url) }

    func makeUIViewController(context: Context) -> QLPreviewController {
        let controller = QLPreviewController()
        controller.dataSource = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: QLPreviewController, context: Context) {}

    /// The one file a QuickLook controller previews.
    final class Source: NSObject, QLPreviewControllerDataSource {
        let url: URL

        init(url: URL) { self.url = url }

        func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }

        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> any QLPreviewItem { url as NSURL }
    }
}
