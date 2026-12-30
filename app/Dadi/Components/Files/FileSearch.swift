import SwiftUI

/// FileSearching gives a page of the file popover its search field, when the page has something to search.
struct FileSearching: ViewModifier {
    @Binding var query: String
    /// The field's prompt; nil leaves the page without a field.
    let content: String?
    /// The keyboard's Search key.
    let submit: () -> Void

    func body(content page: Content) -> some View {
        if let prompt = content {
            page.searchable(text: $query, placement: .navigationBarDrawer(displayMode: .automatic), prompt: Text(prompt))
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .onSubmit(of: .search, submit)
                // The page keeps its header while it is searched, so its text has the same soft edge at the top.
                .searchPresentationToolbarBehavior(.avoidHidingContent)
        } else {
            page
        }
    }
}

extension View {
    /// While a page is searched (`on`), fades it out at the top of what stands at its foot (the find bar, the search field)
    /// and leaves it undrawn under them, so nothing reads behind or between the two.
    func endsAboveFoot(_ on: Bool) -> some View {
        mask {
            VStack(spacing: 0) {
                Color.black
                if on { LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: Spacing.x6) }
            }
            .ignoresSafeArea(edges: on ? .top : .all)
        }
    }
}

/// FileFindBar is the foot of a file being searched: which match is on show of how many, and the steps to the one before
/// and after; "No matches" when the words are not in the file. The page
/// ends above it (``endsAboveFoot``), so nothing reads behind it or the search field below.
struct FileFindBar: View {
    let matches: [FindMatch]
    @Binding var found: FindMatch?

    var body: some View {
        HStack(spacing: Spacing.x3) {
            Text(matches.isEmpty ? "No matches" : "\((found.flatMap(matches.firstIndex) ?? 0) + 1) of \(matches.count)")
                .font(.subheadline).foregroundStyle(.inkMuted).monospacedDigit()
            Spacer(minLength: 0)
            Button("Previous match", systemImage: "chevron.up") { step(-1) }
            Button("Next match", systemImage: "chevron.down") { step(1) }
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .tint(.sageDeep)
        .disabled(matches.isEmpty)
        .padding(.horizontal, Spacing.x4)
        .frame(minHeight: 44)
        .glassEffect(.regular, in: .capsule)
        .padding(.horizontal, Spacing.x4)
        .padding(.bottom, Spacing.x2)
    }

    private func step(_ by: Int) {
        guard !matches.isEmpty else { return }
        let index = found.flatMap(matches.firstIndex) ?? (by > 0 ? -1 : 0)
        found = matches[(index + by + matches.count) % matches.count]
    }
}

/// FileSearch is what a folder's search field finds: files and folders by name anywhere in the home, those under the
/// folder on show first (Nas POST /fs/find), each with the folder it is in. A tap opens one; in pick mode a file is picked.
struct FileSearch: View {
    let query: String
    let folder: FileLink
    /// Pick mode's selection; nil when the viewer is only showing.
    let picked: Binding<[FileLink]>?
    /// Shows a found file or folder on top of this page.
    let open: (FileLink) -> Void

    @Environment(FilesStore.self) private var files
    @State private var result: Result<NasFound, FailedSearch>?

    /// A search that did not answer, with what Nas said.
    struct FailedSearch: Error { let message: String }

    var body: some View {
        Group {
            switch result {
            case nil:
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failure(let failed):
                ContentUnavailableView("Search didn’t answer", systemImage: "exclamationmark.triangle", description: Text(failed.message))
            case .success(let found) where found.entries.isEmpty:
                ContentUnavailableView(found.indexing ? "Still reading the home" : "No matches", systemImage: "magnifyingglass")
            case .success(let found):
                List(found.entries) { entry in row(entry) }
                    .scrollContentBackground(.hidden)
                    .accessibilityIdentifier("file-search-results")
            }
        }
        .task(id: query) {
            // One request once the typing pauses, not one for each letter.
            guard (try? await Task.sleep(for: .milliseconds(250))) != nil else { return }
            do {
                #if DEBUG && targetEnvironment(simulator)
                let began = ContinuousClock.now
                #endif
                result = .success(try await files.find(query, near: folder.path))
                #if DEBUG && targetEnvironment(simulator)
                if case .success(let found) = result { LandingLog.note("find results=\(found.entries.count) indexing=\(found.indexing) took=\(began.duration(to: .now))") }
                #endif
            } catch is CancellationError {
                return
            } catch {
                #if DEBUG && targetEnvironment(simulator)
                LandingLog.note("find failed")
                #endif
                result = .failure(FailedSearch(message: error.localizedDescription))
            }
        }
    }

    private func row(_ entry: NasFound.Entry) -> some View {
        let target = FileLink(path: entry.path, folder: entry.isDir)
        let chosen = picked?.wrappedValue.contains(target) == true
        return Button {
            if let picked, !entry.isDir {
                if let index = picked.wrappedValue.firstIndex(of: target) { picked.wrappedValue.remove(at: index) } else { picked.wrappedValue.append(target) }
            } else {
                open(target)
            }
        } label: {
            HStack(spacing: Spacing.x3) {
                Image(systemName: picked != nil && !entry.isDir ? (chosen ? "checkmark.circle.fill" : "circle") : FileSymbol.of(path: entry.path, folder: entry.isDir))
                    .foregroundStyle(.sageDeep).frame(minWidth: 24)
                VStack(alignment: .leading, spacing: 0) {
                    Text(target.name).foregroundStyle(.ink).lineLimit(1).truncationMode(.middle)
                    Text(Self.place(of: entry.path)).font(.caption).foregroundStyle(.inkMuted).lineLimit(1).truncationMode(.head)
                }
                Spacer(minLength: 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .accessibilityValue(picked == nil || entry.isDir ? "" : chosen ? "Picked" : "Not picked")
        .listRowBackground(Color.clear)
    }

    /// The folder `path` is in, from Home: `Home › Documents › Receipts`.
    nonisolated static func place(of path: String) -> String {
        FileLink.trail(of: path).dropLast().enumerated().map { $0.offset == 0 && $0.element.path == FileLink.home ? "Home" : $0.element.name }.joined(separator: " › ")
    }
}
