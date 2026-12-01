import SwiftUI
import UIKit

/// A vault item's popover, in the agent sheet's language: the type's glyph and the item's name centred in line (its site
/// under them when it has one), then one card of what can be copied (username, the masked password with its eye, the
/// one-time code with its countdown ring, the type's other secrets masked, its plain fields and the website as a quiet
/// link), the notes behind Show, the type's other details, and a small card of where it is filed and when it changed.
/// A tap on a row copies it (a secret asks Face ID first) and the row says Copied for a moment; the website's row opens the
/// site. Holding a row offers Copy and, for the password, Reveal or Hide; holding the header offers Open site, the favorite
/// star and Delete. Secrets stay masked until revealed and never leave the item but by copy (local only, 90 s).
struct ItemDetail: View {
    let item: ChaaviItem
    let store: ChaaviStore
    let vault: VaultLock
    /// Puts a value on the clipboard (local only, for 90 s) with the words that say so.
    let copy: (String, String) -> Void
    /// Reveals the password once the popover is up (asking Face ID), as the row's hold menu asks.
    var reveals = false
    /// Stars or unstars the item.
    let toggleFavorite: () -> Void
    /// Asks to delete the item; the page confirms.
    let delete: () -> Void

    @Environment(\.openURL) private var openURL
    @State private var password: String?
    @State private var totp: ChaaviTotp?
    /// When the shown code was read, which its countdown runs from.
    @State private var totpAt = Date.now
    @State private var notes: String?
    @State private var problem: String?
    /// The row just copied, which says so for a moment.
    @State private var copied: String?
    @State private var copies = 0

    private var login: ChaaviItem.Login? { item.login }
    private var site: URL? { item.host.flatMap { URL(string: "https://\($0)") } }
    /// The item as the vault holds it now (its star may have changed since it opened).
    private var current: ChaaviItem { store.items.first { $0.id == item.id } ?? item }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.x3) {
                PopoverHeader(symbol: ChaaviTypeIcon.symbol(item.type), title: item.name, description: item.host)
                    .contentShape(.contextMenuPreview, .rect(cornerRadius: Radius.card))
                    .contextMenu { headerMenu }
                if !fieldRows.isEmpty { card(fieldRows) }
                if item.hasNotes { notesCard }
                if !detailFacts.isEmpty { card(detailFacts.map { fact in .plain(id: fact.label, label: fact.label, value: fact.value) }) }
                card(metadata)
                if let problem { ProblemLabel(problem) }
            }
            .padding(.horizontal, Spacing.x5)
            .padding(.top, Spacing.x6)
            .padding(.bottom, Spacing.x6)
            .popoverContent()
        }
        .scrollBounceBehavior(.basedOnSize)
        .popoverPresentation()
        .sensoryFeedback(.success, trigger: copies)
        .task { if reveals, login?.hasPassword == true, password == nil { togglePassword() } }
        .task(id: totp?.code) {
            guard let shown = totp else { return }
            do {
                try await Task.sleep(for: .seconds(shown.remaining))
                totp = try await store.totp(of: item.id)
                totpAt = .now
            } catch is CancellationError {
                return
            } catch {
                problem = error.localizedDescription
            }
        }
    }

    /// One row of a card.
    private enum Row: Identifiable {
        /// A value the item carries in the clear; a tap copies it.
        case plain(id: String, label: String, value: String)
        /// A secret Chaavi reveals on request; a tap copies it after Face ID.
        case secret(ChaaviCopyField)
        case password
        case code
        case website(String)

        var id: String {
            switch self {
            case .plain(let id, _, _): id
            case .secret(let field): field.id
            case .password: "password"
            case .code: "code"
            case .website: "website"
            }
        }
    }

    /// What can be copied, in the order a login reads: username, password, code, the type's other secrets, its plain fields,
    /// then the website.
    private var fieldRows: [Row] {
        var rows: [Row] = []
        if let username = login?.username { rows.append(.plain(id: "username", label: "Username", value: username)) }
        if login?.hasPassword == true { rows.append(.password) }
        if login?.hasTotp == true { rows.append(.code) }
        for field in item.copyFields where !["password", "code", "notes", "username"].contains(field.id) {
            if case .text(let value) = field.source {
                rows.append(.plain(id: field.id, label: field.title, value: value))
            } else {
                rows.append(.secret(field))
            }
        }
        if let host = item.host { rows.append(.website(host)) }
        return rows
    }

    /// The type's own details that are not already a copyable row.
    private var detailFacts: [(label: String, value: String)] {
        let shown = Set(item.copyFields.map(\.title))
        return Self.facts(of: item).filter { !shown.contains($0.label) }
    }

    /// What the item is, where it is filed and when it changed.
    private var metadata: [Row] {
        var rows: [Row] = [.plain(id: "kind", label: "Type", value: ChaaviItem.kindName(item.type))]
        if let folder = store.folders.first(where: { $0.id == item.folderId })?.name {
            rows.append(.plain(id: "folder", label: "Folder", value: folder.split(separator: FolderTree.separator).joined(separator: " › ")))
        }
        if let changed = item.revisionDate { rows.append(.plain(id: "updated", label: "Updated", value: RelativeAge.text(changed, now: .now))) }
        return rows
    }

    private func card(_ rows: [Row]) -> some View {
        PopoverCard {
            ForEach(rows) { row in
                self.row(row)
                if row.id != rows.last?.id { Hairline() }
            }
        }
    }

    @ViewBuilder
    private func row(_ row: Row) -> some View {
        switch row {
        case .plain(let id, let label, let value):
            line(label: label, id: id, tap: { put(value, id: id, label) }) { Text(value).spokenAges(value) } menu: {
                Button { put(value, id: id, label) } label: { Label("Copy", systemImage: "doc.on.doc") }
            }
        case .secret(let field):
            line(label: field.title, id: field.id, tap: { perform(field) }) { Text("••••••••").font(.body.monospaced()) } menu: {
                Button { perform(field) } label: { Label("Copy", systemImage: "doc.on.doc") }
            }
        case .password:
            let field = item.copyFields.first { $0.id == "password" }
            line(label: "Password", id: "password", tap: { field.map(perform) }) {
                HStack(spacing: Spacing.x2) {
                    Text(password ?? "••••••••••").font(.body.monospaced()).lineLimit(1)
                    Button(action: togglePassword) { Image(systemName: password == nil ? "eye" : "eye.slash").foregroundStyle(.sageDeep) }
                        .buttonStyle(.plain)
                        .accessibilityLabel(password == nil ? "Reveal password" : "Hide password")
                }
            } menu: {
                if let field { Button { perform(field) } label: { Label("Copy", systemImage: "doc.on.doc") } }
                Button(action: togglePassword) { Label(password == nil ? "Reveal" : "Hide", systemImage: password == nil ? "eye" : "eye.slash") }
            }
        case .code:
            let field = item.copyFields.first { $0.id == "code" }
            line(label: "One-time code", id: "code", tap: { field.map(perform) }) {
                if let totp {
                    HStack(spacing: Spacing.x2) {
                        Text(totp.code.chunked).font(.body.monospaced()).contentTransition(.numericText())
                        TimelineView(.periodic(from: .now, by: 1)) { context in
                            let left = max(0, Double(totp.remaining) - context.date.timeIntervalSince(totpAt))
                            Circle()
                                .trim(from: 0, to: left / Double(max(totp.period, 1)))
                                .stroke(Color.sageDeep, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                                .background { Circle().stroke(Color.sageLine, lineWidth: 2.5) }
                                .frame(width: 16, height: 16)
                                .accessibilityLabel("\(Int(left)) seconds left")
                        }
                    }
                } else {
                    Button("Show") { run { totp = try await store.totp(of: item.id); totpAt = .now } }.buttonStyle(.plain).foregroundStyle(.sageDeep)
                }
            } menu: {
                if let field { Button { perform(field) } label: { Label("Copy", systemImage: "doc.on.doc") } }
            }
        case .website(let host):
            line(label: "Website", id: "website", tap: { site.map { openURL($0) } }) { Text(host).foregroundStyle(.sageDeep) } menu: {
                if let site { Button { openURL(site) } label: { Label("Open \(host)", systemImage: "safari") } }
                Button { put(host, id: "website", "Website") } label: { Label("Copy", systemImage: "doc.on.doc") }
            }
        }
    }

    /// A row as a button across its width: the label, the value (or Copied for a moment after a copy) and a hold menu.
    private func line<Value: View, Menu: View>(label: String, id: String, tap: @escaping () -> Void, @ViewBuilder value: @escaping () -> Value, @ViewBuilder menu: @escaping () -> Menu) -> some View {
        Button(action: tap) {
            PopoverFact(label: label) {
                if copied == id {
                    Label("Copied", systemImage: "checkmark").foregroundStyle(.sageDeep)
                } else {
                    value()
                }
            }
            .padding(.vertical, Spacing.x2)
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .contextMenu { menu() }
    }

    /// The item's notes behind Show (Face ID), in full once shown.
    private var notesCard: some View {
        let field = item.copyFields.first { $0.id == "notes" } ?? ChaaviCopyField(id: "notes", title: "Notes", symbol: "note.text", source: .reveal("notes"))
        return PopoverCard(title: "Notes") {
            if let notes {
                Text(notes).font(.subheadline).foregroundStyle(.ink).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, Spacing.x2)
            } else {
                Button("Show notes") { run { notes = try await store.reveal("notes", of: item.id) } }
                    .buttonStyle(.plain)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.sageDeep)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            }
        }
        .contextMenu {
            Button { perform(field) } label: { Label("Copy notes", systemImage: "doc.on.doc") }
        }
    }

    @ViewBuilder
    private var headerMenu: some View {
        if let site, let host = item.host {
            Button { openURL(site) } label: { Label("Open \(host)", systemImage: "safari") }
        }
        Button(action: toggleFavorite) {
            Label(current.favorite ? "Remove from favorites" : "Add to favorites", systemImage: current.favorite ? "star.slash" : "star")
        }
        Button(role: .destructive, action: delete) { Label("Delete", systemImage: "trash") }
    }

    /// Copies a value the item carries in the clear, and says so on its row.
    private func put(_ value: String, id: String, _ label: String) {
        copy(value, "\(label) copied")
        flash(id)
    }

    /// Copies one secret: Face ID first, then the clipboard; its row says so.
    private func perform(_ field: ChaaviCopyField) {
        Task {
            do {
                copy(try await store.value(of: field, in: item), "\(field.title) copied")
                problem = nil
                flash(field.id)
            } catch {
                problem = error.localizedDescription
            }
        }
    }

    /// Shows Copied on row `id` for a moment.
    private func flash(_ id: String) {
        copied = id
        copies += 1
        Task {
            do { try await Task.sleep(for: .seconds(1.5)) } catch { return }
            if copied == id { copied = nil }
        }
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
