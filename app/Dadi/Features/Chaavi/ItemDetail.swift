import LocalAuthentication
import SwiftUI
import UIKit

/// An item's sheet in the shared detail anatomy: its name over its kind, site and folder, then its username, a password that
/// stays masked until it is revealed, the current one-time code with its countdown, its website and when it was updated as
/// fact rows, then one smart copy control (the password, the code when it has only that, a menu when it holds several
/// secrets) and open site. Every secret asks for Face ID first.
struct ItemDetail: View {
    let item: ChaaviItem
    let store: ChaaviStore
    let vault: VaultLock
    let copy: (String, String) -> Void
    /// Reveals the password once the sheet is up (asking Face ID), as the row's hold menu asks.
    var reveals = false

    @Environment(\.openURL) private var openURL
    @State private var password: String?
    @State private var totp: ChaaviTotp?
    @State private var problem: String?

    private var login: ChaaviItem.Login? { item.login }
    private var site: URL? { item.host.flatMap { URL(string: "https://\($0)") } }

    var body: some View { sheet }

    /// The full path of the folder the item is filed in.
    private var folderPath: String? { store.folders.first { $0.id == item.folderId }?.name }

    private var sheet: some View {
        let items = rail
        let fields = item.copyFields
        return DetailSheet(title: item.name, hasFacts: true, hasRail: !items.isEmpty || !fields.isEmpty, hasSections: problem != nil) {
            HStack(spacing: Spacing.x3) {
                ChaaviTypeTile(type: item.type, size: 44)
                SituationLine(tone: .rest, text: [ChaaviItem.kindName(item.type), item.host, folderPath.map { "in \($0.split(separator: FolderTree.separator).joined(separator: " › "))" }].compactMap { $0 }.joined(separator: " · "))
            }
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
            ForEach(Self.facts(of: item), id: \.label) { FactRow(label: $0.label, value: $0.value) }
            if let updated = item.updated() { FactRow(label: "Updated", value: updated) }
        } rail: {
            SmartCopyMenu(fields: fields, perform: perform)
            ActionRail(items: items)
        } sections: {
            if let problem {
                ProblemLabel(problem)
            }
        }
        .task {
            if reveals, login?.hasPassword == true, password == nil { togglePassword() }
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
        site.map { url in [.action(title: "Open site", symbol: "safari", run: { openURL(url) })] } ?? []
    }

    /// Copies one value: Face ID first for a secret, then the clipboard.
    private func perform(_ field: ChaaviCopyField) {
        Task {
            do {
                copy(try await store.value(of: field, in: item), "\(field.title) copied")
                problem = nil
            } catch {
                problem = error.localizedDescription
            }
        }
    }

    /// The type's own non-secret fields, labelled, in the order a card or a form lists them.
    private static func facts(of item: ChaaviItem) -> [(label: String, value: String)] {
        let keys: [(String, String)] = switch item.type {
        case "card": [("cardholderName", "Cardholder"), ("brand", "Brand"), ("expMonth", "Expires month"), ("expYear", "Expires year")]
        case "bankAccount": [("bankName", "Bank"), ("accountType", "Account type"), ("routingNumber", "Routing number")]
        case "identity": [("email", "Email"), ("phone", "Phone"), ("company", "Company")]
        case "driversLicense": [("issuingState", "State"), ("licenseClass", "Class"), ("expirationDate", "Expires")]
        case "passport": [("issuingCountry", "Country"), ("nationality", "Nationality"), ("expirationDate", "Expires")]
        case "sshKey": [("keyFingerprint", "Fingerprint")]
        default: []
        }
        return keys.compactMap { key, label in item.detail?.text(key).map { (label: label, value: $0) } }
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
