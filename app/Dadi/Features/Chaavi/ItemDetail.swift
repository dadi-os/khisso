import SwiftUI

/// A vault item's popover, opened after Face ID: the type's glyph and the item's name centred (its site under them), its
/// actions as a row of glass buttons (open the site, star, delete), then one card of its fields in the order a login reads
/// (username, password, one-time code, the type's other secrets and plain fields, the website), its notes, the type's other
/// details, and a quiet card of what it is, where it is filed, when it was last used and by whom, and when it changed. Every field has its own copy button that answers in
/// place with a check and a haptic; secrets show dots until one tap reveals them, and everything revealed is hidden again
/// when the popover closes or the app leaves the screen. Copies stay on this device and clear after 90 s.
struct ItemDetail: View {
    let item: ChaaviItem
    let store: ChaaviStore
    let vault: VaultLock
    /// Puts a value on this device's clipboard (local only, for 90 s).
    let copy: (String) -> Void
    /// Opens with the password revealed, as the row's hold menu asks.
    var reveals = false
    /// Stars or unstars the item.
    let toggleFavorite: () -> Void
    /// Asks to delete the item; the page confirms.
    let delete: () -> Void

    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var phase
    /// The secrets revealed now, by field id (the password, the notes, a card's number).
    @State private var shown: [String: String] = [:]
    @State private var totp: ChaaviTotp?
    /// When the shown code was read, which its countdown runs from.
    @State private var totpAt = Date.now
    @State private var problem: String?

    private var login: ChaaviItem.Login? { item.login }
    private var site: URL? { item.host.flatMap { URL(string: "https://\($0)") } }
    /// The item as the vault holds it now (its star may have changed since it opened).
    private var current: ChaaviItem { store.items.first { $0.id == item.id } ?? item }

    var body: some View {
        ScrollView {
            VStack(spacing: Spacing.x4) {
                PopoverHeader(symbol: ChaaviTypeIcon.symbol(item.type), title: item.name, description: item.host)
                actions
                if !fieldRows.isEmpty { card(fieldRows) }
                if item.hasNotes { PopoverCard { notes } }
                if !detailFacts.isEmpty { card(detailFacts.map { .plain(id: $0.label, label: $0.label, value: $0.value) }) }
                PopoverCard {
                    ForEach(Array(metadata.enumerated()), id: \.offset) { index, fact in
                        PopoverFact(label: fact.label) { Text(fact.value).spokenAges(fact.value) }.padding(.vertical, Spacing.x2)
                        if index < metadata.count - 1 { Hairline() }
                    }
                }
                if let problem { ProblemLabel(problem) }
            }
            .padding(.horizontal, Spacing.x5)
            .padding(.vertical, Spacing.x6)
            .popoverContent()
        }
        .scrollBounceBehavior(.basedOnSize)
        .popoverPresentation()
        .task { if reveals, let field = field("password") { toggle(field) } }
        .task(id: totp?.code) {
            guard let current = totp else { return }
            do {
                try await Task.sleep(for: .seconds(current.remaining))
                totp = try await store.totp(of: item.id)
                totpAt = .now
            } catch is CancellationError {
                return
            } catch {
                problem = error.localizedDescription
            }
        }
        .onChange(of: phase) { _, now in if now != .active { hide() } }
        .onDisappear(perform: hide)
    }

    /// Open the site, star and delete, as glass buttons under the header.
    private var actions: some View {
        HStack(spacing: Spacing.x4) {
            if let site, let host = item.host {
                Button { openURL(site) } label: { Image(systemName: "safari") }
                    .accessibilityLabel("Open \(host)")
            }
            Button(action: toggleFavorite) { Image(systemName: current.favorite ? "star.fill" : "star") }
                .accessibilityLabel(current.favorite ? "Remove from favorites" : "Add to favorites")
            Button(role: .destructive, action: delete) { Image(systemName: "trash").foregroundStyle(.danger) }
                .accessibilityLabel("Delete")
        }
        .font(.body.weight(.medium))
        .foregroundStyle(.sageDeep)
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .controlSize(.large)
    }

    /// One field of the item's cards.
    private enum Row: Identifiable {
        /// A value the item carries in the clear.
        case plain(id: String, label: String, value: String)
        /// A secret Chaavi reveals on request (the password, a card's number).
        case secret(ChaaviCopyField)
        case code(ChaaviCopyField)
        case website(String)

        var id: String {
            switch self {
            case .plain(let id, _, _): id
            case .secret(let field), .code(let field): field.id
            case .website: "website"
            }
        }
    }

    /// What can be copied, in the order a login reads: username, password, code, the type's other secrets and plain fields,
    /// then the website.
    private var fieldRows: [Row] {
        var rows: [Row] = []
        if let username = login?.username { rows.append(.plain(id: "username", label: "Username", value: username)) }
        if let password = field("password") { rows.append(.secret(password)) }
        if let code = field("code") { rows.append(.code(code)) }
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

    /// The type's own details that are not already a field.
    private var detailFacts: [(label: String, value: String)] {
        let shown = Set(item.copyFields.map(\.title))
        return Self.facts(of: item).filter { !shown.contains($0.label) }
    }

    /// What the item is, where it is filed and when it changed.
    private var metadata: [(label: String, value: String)] {
        var facts = [(label: "Type", value: ChaaviItem.kindName(item.type))]
        if let folder = store.folders.first(where: { $0.id == item.folderId })?.name {
            facts.append((label: "Folder", value: folder.split(separator: FolderTree.separator).joined(separator: " › ")))
        }
        facts += current.usedFacts()
        if let changed = item.revisionDate { facts.append((label: "Updated", value: RelativeAge.text(changed, now: .now))) }
        return facts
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
        case .plain(_, let label, let value):
            ItemField(label: label, copy: { await put(value) }) { Text(value).spokenAges(value) }
        case .secret(let field):
            ItemField(label: field.title, secret: true, revealed: shown[field.id] != nil, toggle: { toggle(field) }, copy: { await copySecret(field) }) {
                Text(shown[field.id] ?? "").lineLimit(2)
            }
        case .code(let field):
            ItemField(label: "One-time code", secret: true, revealed: totp != nil, toggle: toggleCode, copy: { await copySecret(field) }) {
                if let totp { code(totp) }
            }
        case .website(let host):
            ItemField(label: "Website", copy: { await put(host) }) {
                Button { site.map { openURL($0) } } label: { Text(host).foregroundStyle(.sageDeep) }.buttonStyle(.plain)
            }
        }
    }

    /// The notes, hidden until revealed like any secret, in full once shown.
    @ViewBuilder
    private var notes: some View {
        let field = field("notes") ?? ChaaviCopyField(id: "notes", title: "Notes", symbol: "note.text", source: .reveal("notes"))
        ItemField(label: "Notes", secret: true, revealed: shown["notes"] != nil, toggle: { toggle(field) }, copy: { await copySecret(field) }) {
            Text(shown["notes"] ?? "").font(.subheadline).frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// The code in two groups of three with a ring counting down to the next one.
    private func code(_ totp: ChaaviTotp) -> some View {
        HStack(spacing: Spacing.x2) {
            Text(totp.code.chunked).contentTransition(.numericText())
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
    }

    private func field(_ id: String) -> ChaaviCopyField? { item.copyFields.first { $0.id == id } }

    /// Copies a value the item carries in the clear.
    private func put(_ value: String) async -> Bool {
        copy(value)
        return true
    }

    /// Copies one secret (the vault is already open from opening the item; it asks again once its hold has run out).
    private func copySecret(_ field: ChaaviCopyField) async -> Bool {
        do {
            copy(try await store.value(of: field, in: item))
            problem = nil
            return true
        } catch {
            problem = error.localizedDescription
            return false
        }
    }

    /// Reveals the secret `field`, or hides it again.
    private func toggle(_ field: ChaaviCopyField) {
        guard shown[field.id] == nil else { shown[field.id] = nil; return }
        Task {
            do {
                shown[field.id] = try await store.value(of: field, in: item)
                problem = nil
            } catch {
                problem = error.localizedDescription
            }
        }
    }

    private func toggleCode() {
        guard totp == nil else { totp = nil; return }
        Task {
            do {
                try await vault.unlock()
                totp = try await store.totp(of: item.id)
                totpAt = .now
                problem = nil
            } catch {
                problem = error.localizedDescription
            }
        }
    }

    /// Hides everything revealed.
    private func hide() {
        shown = [:]
        totp = nil
    }
}
