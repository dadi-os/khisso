import LocalAuthentication
import SwiftUI
import UIKit

/// An item's sheet in the shared detail anatomy: its name over its kind and site, then its username, a password that
/// stays masked until it is revealed, the current one-time code with its countdown and its website as fact rows, and
/// one rail of copy and open actions. Every secret asks for Face ID first.
struct ItemDetail: View {
    let item: ChaaviItem
    let store: ChaaviStore
    let vault: VaultLock
    let copy: (String, String) -> Void
    /// Closes the sheet and scopes the list to a folder path (nil for the whole vault).
    let browse: (String?) -> Void

    @Environment(\.openURL) private var openURL
    @State private var password: String?
    @State private var totp: ChaaviTotp?
    @State private var problem: String?

    private var login: ChaaviItem.Login? { item.login }
    private var site: URL? { item.host.flatMap { URL(string: "https://\($0)") } }

    var body: some View {
        VStack(spacing: 0) {
            Breadcrumb(steps: FolderTree.steps(path: folderPath, item: item.name, browse: browse), label: "Folder path")
                .padding(.horizontal, SheetLayout.inset)
                .padding(.top, Spacing.x4)
            sheet
        }
    }

    /// The full path of the folder the item is filed in.
    private var folderPath: String? { store.folders.first { $0.id == item.folderId }?.name }

    private var sheet: some View {
        let items = rail
        return DetailSheet(title: item.name, hasFacts: login != nil, hasRail: !items.isEmpty, hasSections: problem != nil) {
            SituationLine(tone: .rest, text: [ChaaviItem.kindName(item.type), item.host].compactMap { $0 }.joined(separator: " · "))
        } facts: {
            if let username = login?.username { FactRow(label: "Username", value: username) }
            if login?.hasPassword == true {
                FactRow(label: "Password", hint: password == nil ? "Tap to show" : "Tap to hide") {
                    Button(action: togglePassword) {
                        Text(password ?? "••••••••••••").font(.footnote.monospaced()).blur(radius: password == nil ? 3 : 0)
                    }
                    .buttonStyle(.plain)
                    .animation(Motion.settle, value: password == nil)
                }
            }
            if login?.hasTotp == true {
                FactRow(label: "One-time code", hint: totp.map { "\($0.remaining) s" }) {
                    if let totp {
                        Text(totp.code.chunked).font(.footnote.monospaced()).contentTransition(.numericText())
                    } else {
                        Button("Show") { run { totp = try await store.totp(of: item.id) } }.buttonStyle(.plain)
                    }
                }
            }
            if let host = item.host { FactRow(label: "Website", value: host) }
        } rail: {
            ActionRail(items: items)
        } sections: {
            if let problem {
                ProblemLabel(problem)
            }
        }
        .task(id: totp?.code) {
            guard let current = totp else { return }
            do {
                try await Task.sleep(for: .seconds(current.remaining))
                totp = try await store.totp(of: item.id)
            } catch is CancellationError {
                return
            } catch {
                problem = error.localizedDescription
            }
        }
    }

    private var rail: [RailItem] {
        var items: [RailItem] = []
        if let username = login?.username { items.append(.action(title: "Copy username", symbol: "doc.on.doc", run: { copy(username, "Username copied") })) }
        if login?.hasPassword == true {
            items.append(.action(title: "Copy password", symbol: "key", emphasis: true) {
                run { copy(try await store.reveal("password", of: item.id), "Password copied") }
            })
        }
        if let totp { items.append(.action(title: "Copy code", symbol: "doc.on.doc", run: { copy(totp.code, "Code copied") })) }
        if let site { items.append(.action(title: "Open site", symbol: "safari", run: { openURL(site) })) }
        return items
    }

    private func togglePassword() {
        if password == nil {
            run { password = try await store.reveal("password", of: item.id) }
        } else {
            password = nil
        }
    }

    /// Unlocks the vault, then runs `work`, showing why if either fails.
    private func run(_ work: @escaping () async throws -> Void) {
        Task {
            do {
                try await vault.unlock()
                try await work()
                problem = nil
            } catch {
                problem = error.localizedDescription
            }
        }
    }
}

extension String {
    /// "123456" as "123 456".
    var chunked: String {
        count == 6 ? "\(prefix(3)) \(suffix(3))" : self
    }
}
