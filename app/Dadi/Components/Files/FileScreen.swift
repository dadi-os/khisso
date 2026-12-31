import SwiftUI

/// FileScreen is one page of the file popover: a file drawn as what it is, or a folder's entries under its path. Its
/// search field finds in the file on show (the matches washed, stepped from the foot) or, on a folder, finds files and
/// folders by name, those under the folder first. A text file has one quiet control that opens it for editing
/// (``FileEditPage``) and, once its words are saved, returns it to reading; a folder's menu makes a file or a folder, and
/// a row's hold renames, moves or trashes it (``FileChanging``). A page follows the box: when the file or folder on show
/// changes there, it is read again.
struct FileScreen: View {
    let link: FileLink
    /// Pick mode's selection; nil when the viewer is only showing.
    let picked: Binding<[FileLink]>?
    /// Shows another file or folder of the box on top of this one.
    let open: (FileLink) -> Void
    /// A folder is being chosen (a move): folders open, files only show, and nothing here can be changed.
    var choosing = false

    @Environment(FilesStore.self) private var files
    @Environment(\.fileTab) private var tab

    private enum Content {
        case loading
        case gone
        case failed(String)
        /// The box did not answer.
        case unreachable
        case file(URL, FileContent)
        case folder([NasFileEntry])

        /// Whether this is a text file the app draws itself.
        var isEditable: Bool { if case .file(_, let shown) = self { shown.isText } else { false } }
    }

    @State private var content = Content.loading
    /// The file's editor while it is open for editing.
    @State private var editor: FileEditor?
    @State private var ask = FileChangeAsk()
    @State private var query = ""
    /// Where the words are in the file on show, and the match the page is at.
    @State private var matches: [FindMatch] = []
    @State private var found: FindMatch?
    /// Whether code wraps or scrolls sideways: his choice, kept between files.
    @AppStorage("files.wrapsCode") private var wraps = true

    var body: some View {
        Group {
            switch content {
            case .loading:
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            case .gone:
                FileGone(link: link) { await load() }
            case .unreachable:
                ContentUnavailableView {
                    Label("Can’t reach the box", systemImage: "wifi.exclamationmark")
                } actions: {
                    Button { Task { await load() } } label: { Text("Try again").fontWeight(.medium) }.buttonStyle(.glass).controlSize(.large)
                }
            case .failed(let message):
                ContentUnavailableView {
                    Label("Could not open \(link.name)", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(message)
                } actions: {
                    Button { Task { await load() } } label: { Text("Try again").fontWeight(.medium) }.buttonStyle(.glass).controlSize(.large)
                }
            case .file(_, let shown) where editor != nil:
                if let editor { FileEditPage(editor: editor, code: shown.isCode(named: link.name)) }
            case .file(_, let shown):
                FilePage(content: shown, link: link, wraps: wraps, query: query, found: found)
                    .onChange(of: query, initial: true) {
                        matches = shown.matches(query)
                        found = matches.first
                    }
                    .endsAboveFoot(finding)
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        if finding { FileFindBar(matches: matches, found: $found) }
                    }
            case .folder where finding:
                FileSearch(query: query, folder: link, picked: picked, open: open)
                    .endsAboveFoot(true)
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
        // One surface for every page of the popover: a pushed page would otherwise bring the system's own.
        .containerBackground(.clear, for: .navigation)
        .modifier(FileSearching(query: $query, content: searchPrompt) { step() })
        .modifier(FileChanging(ask: ask, reload: { await load(quietly: true) }, open: open))
        .onChange(of: files.changeCount) { seen, _ in Task { await follow(since: seen) } }
        .onChange(of: editor?.gone) { Task { await leaveGone() } }
        .navigationTitle(link.name)
        .navigationBarTitleDisplayMode(.inline)
        .modifier(FileTabTitle(link: link))
        .toolbar {
            if picked == nil, !choosing {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if case .file(_, let shown) = content, shown.isText {
                        Button { Task { await toggleEditing() } } label: { Label(editor == nil ? "Edit" : "Read", systemImage: editor == nil ? "pencil" : "book") }
                            .accessibilityIdentifier("file-edit")
                    }
                    if case .file(let url, _) = content, editor == nil {
                        ShareLink(item: url)
                    }
                    Menu {
                        if case .folder = content {
                            Button("New file", systemImage: "doc.badge.plus") { ask.ask(.file(in: link.path)) }
                            Button("New folder", systemImage: "folder.badge.plus") { ask.ask(.folder(in: link.path)) }
                        }
                        if case .file(_, .lines(_, language: .some)) = content {
                            Toggle("Wrap lines", systemImage: "text.word.spacing", isOn: $wraps)
                        }
                        FileLinkCopies(link: link)
                    } label: {
                        Label("More", systemImage: "ellipsis")
                    }
                }
            }
        }
        .task { await load() }
    }

    /// Whether there are words to look for.
    private var finding: Bool { !query.trimmingCharacters(in: .whitespaces).isEmpty }

    /// What the search field says it looks in; nil for a page with nothing to search (a PDF, a picture, an error).
    private var searchPrompt: String? {
        guard editor == nil, !choosing else { return nil }
        return switch content {
        // The search reaches the whole home, this folder's own first, so it does not name the folder.
        case .folder: "Search files"
        case .file(_, .markdown), .file(_, .lines): "Find in \(link.name)"
        default: nil
        }
    }

    /// Goes to the next match, round to the first after the last.
    private func step() {
        guard let found, let index = matches.firstIndex(of: found) else { return self.found = matches.first }
        self.found = matches[(index + 1) % matches.count]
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
        let changes = picked == nil && !choosing ? ask.items(target) { Task { await trash(target) } } : []
        let menu = entry.kind == .symlink || choosing ? [] : [tab?.moveItems(target) ?? [], [HoldItem(title: "Open", symbol: "arrow.up.forward.app") { open(target) }], FileLinkCopies.items(target)] + changes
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
            .disabled(entry.kind == .symlink || (choosing && entry.kind != .folder))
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

    /// Opens the file for editing, or saves and returns it to reading with the words as they now stand.
    private func toggleEditing() async {
        guard let editor else {
            editor = try? await LocalNotice.watching("files.edit", "Couldn’t open \(link.name) for editing") { try await files.editor(of: link.path) }
            return
        }
        await editor.flush()
        // Words the box does not hold yet stay on the page that says why, with what can be done about it.
        guard !editor.doc.dirty else { return }
        if case .file(let url, _) = content, (try? editor.text.write(to: url, atomically: true, encoding: .utf8)) != nil {
            content = .file(url, await FileContent.read(url, name: link.name, size: Int64(editor.text.utf8.count), folder: FileLink.trail(of: link.path).dropLast().last?.path))
        }
        self.editor = nil
    }

    /// Moves `target` to the trash and reads the listing again, whatever came of it.
    private func trash(_ target: FileLink) async {
        ask.fault = nil
        do {
            try await files.trash(target)
        } catch {
            ask.fault = LinkFault.isUnreachable(error) ? "Can’t reach the box" : error.localizedDescription
        }
        await load(quietly: true)
    }

    /// The box announced changes after the count `seen`: the file on show, the folder listed, or a path that was gone or
    /// out of reach is read again when one was its own. An open editor follows by itself.
    private func follow(since seen: Int) async {
        guard editor == nil else { return }
        switch content {
        case .loading: break
        case .folder: if files.changed(since: seen, at: link.path, folder: true) { await load(quietly: true) }
        case .file, .gone, .failed, .unreachable: if files.changed(since: seen, at: link.path, folder: false) { await load(quietly: true) }
        }
    }

    /// The file being edited is gone from the box with nothing unsaved: the page says so in place of an editor.
    private func leaveGone() async {
        guard let editor, editor.gone, !editor.doc.dirty else { return }
        self.editor = nil
        await load(quietly: true)
    }

    private func load(quietly: Bool = false) async {
        if !quietly { content = .loading }
        do {
            let entry = try await files.stat(link.path)
            if entry.kind == .folder {
                content = .folder(try await files.list(entry.path).entries)
            } else {
                let url = try await files.download(entry)
                #if DEBUG && targetEnvironment(simulator)
                let began = ContinuousClock.now
                #endif
                content = .file(url, await FileContent.read(url, name: entry.name, size: entry.size, folder: FileLink.trail(of: entry.path).dropLast().last?.path))
                #if DEBUG && targetEnvironment(simulator)
                LandingLog.note("file=\(entry.name) bytes=\(entry.size) read=\(began.duration(to: .now))")
                #endif
                // Words the box never took open as they were left, and a file just made opens ready to be written.
                if editor == nil, !choosing, picked == nil, files.takeFresh(entry.path) || files.hasDraft(entry.path), content.isEditable {
                    editor = try? await files.editor(of: entry.path)
                }
            }
        } catch is CancellationError {
            return
        } catch where BoxFiles.isGone(error) {
            content = .gone
            // A file tab whose place was removed moves to the folder that held it, once no unsaved words of it are kept.
            if let tab, tab.place.path == link.path, !files.hasDraft(link.path), let parent = FileLink.trail(of: link.path).dropLast().last { tab.move(parent) }
        } catch where LinkFault.isUnreachable(error) {
            content = .unreachable
        } catch {
            content = .failed(error.localizedDescription)
        }
    }
}
