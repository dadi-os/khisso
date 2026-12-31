import SwiftUI

/// What a folder page is asking for: a name for something new or for a rename, or the folder to move something into.
@MainActor
@Observable
final class FileChangeAsk {
    /// What a name is being asked for.
    enum Naming: Identifiable, Equatable {
        case file(in: String)
        case folder(in: String)
        case rename(FileLink)

        var id: String {
            switch self {
            case .file(let folder): "file:\(folder)"
            case .folder(let folder): "folder:\(folder)"
            case .rename(let link): "rename:\(link.path)"
            }
        }

        /// The alert's title: what is being made, or the name of what is being renamed.
        var title: String {
            switch self {
            case .file: "New file"
            case .folder: "New folder"
            case .rename(let link): link.name
            }
        }

        /// The button that makes the change.
        var confirm: String {
            if case .rename = self { "Rename" } else { "Create" }
        }
    }

    var naming: Naming?
    /// The name being typed.
    var name = ""
    /// What is being moved, while its new folder is chosen.
    var moving: FileLink?
    /// Why the last change was not made, said at the page's foot until the next one.
    var fault: String?

    /// Asks for a name, starting from `suggested`.
    func ask(_ naming: Naming, suggested: String = "") {
        (name, fault) = (suggested, nil)
        self.naming = naming
    }

    /// The hold menu's lines that change `link`: Rename and Move, then Move to Trash.
    func items(_ link: FileLink, trash: @escaping () -> Void) -> [[HoldItem]] {
        [[HoldItem(title: "Rename", symbol: "pencil") { self.ask(.rename(link), suggested: link.name) },
          HoldItem(title: "Move", symbol: "folder") { (self.fault, self.moving) = (nil, link) }],
         [HoldItem(title: "Move to Trash", symbol: "trash", destructive: true, perform: trash)]]
    }
}

/// FileChanging gives a folder page its changes to the home: a new file or folder and a rename ask for the name in the
/// system's alert, a move opens the file popover at the folder the thing is in to choose another (its path leads up
/// to Home), and the trash takes the thing at once (a shake puts it back). A change that is refused says why at the page's foot and the listing is read again, so the page
/// always shows what the box holds.
struct FileChanging: ViewModifier {
    let ask: FileChangeAsk
    /// Reads the listing again after a change, made or refused.
    let reload: () async -> Void
    /// Shows something just made.
    let open: (FileLink) -> Void

    @Environment(FilesStore.self) private var files

    func body(content: Content) -> some View {
        @Bindable var ask = ask
        content
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if let fault = ask.fault {
                    Text(fault).font(.subheadline).foregroundStyle(Color.ink)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .padding(.horizontal, Spacing.x5)
                        .glassEffect(.regular, in: .rect(cornerRadius: Radius.card, style: .continuous))
                        .padding(.horizontal, Spacing.x4).padding(.bottom, Spacing.x2)
                        .accessibilityIdentifier("file-change-fault")
                }
            }
            .alert(ask.naming?.title ?? "", isPresented: Binding(get: { ask.naming != nil }, set: { if !$0 { ask.naming = nil } }), presenting: ask.naming) { naming in
                TextField("Name", text: $ask.name).textInputAutocapitalization(.never).autocorrectionDisabled()
                Button(naming.confirm) { Task { await settle(naming) } }
                Button("Cancel", role: .cancel) {}
            }
            .sheet(item: $ask.moving) { moving in
                FileViewer(link: FileLink.trail(of: moving.path).dropLast().last ?? FileLink(path: FileLink.home, folder: true), place: { folder in
                    Task { await change { _ = try await files.move(moving, into: folder.path) } }
                })
            }
    }

    private func settle(_ naming: FileChangeAsk.Naming) async {
        let typed = ask.name
        await change {
            switch naming {
            case .file(let folder): open(try await files.newFile(named: typed, in: folder))
            case .folder(let folder): _ = try await files.newFolder(named: typed, in: folder)
            case .rename(let link): _ = try await files.rename(link, to: typed)
            }
        }
    }

    /// Runs one change and reads the listing again whatever came of it.
    private func change(_ action: () async throws -> Void) async {
        ask.fault = nil
        do {
            try await action()
        } catch {
            ask.fault = LinkFault.isUnreachable(error) ? "Can’t reach the box" : error.localizedDescription
        }
        await reload()
    }
}
