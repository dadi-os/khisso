import SwiftUI

/// SmartCopyMenu is the one copy control of an item's sheet. With one secret (a password, a card number) a tap copies it;
/// with several (a password and a one-time code) a tap opens a small menu of them, and the plain fields (a username) ride
/// along in that menu. A single secret with plain fields keeps its one tap, and a press and hold opens the same menu.
/// Face ID is asked by whoever performs the copy, not here.
struct SmartCopyMenu: View {
    let fields: [ChaaviCopyField]
    /// Copies one field.
    let perform: (ChaaviCopyField) -> Void

    private var secrets: [ChaaviCopyField] { fields.filter(\.secret) }

    var body: some View {
        if let only = singleTap {
            if fields.count == 1 {
                Button { perform(only) } label: { label("Copy \(only.title.lowercased())", only.symbol) }
            } else {
                Menu { items } label: { label("Copy \(only.title.lowercased())", only.symbol) } primaryAction: { perform(only) }
            }
        } else if !fields.isEmpty {
            Menu { items } label: { label("Copy", "doc.on.doc", chevron: true) }
        }
    }

    /// The field a tap copies: the only secret, or the only field; nil when a tap should open the menu.
    private var singleTap: ChaaviCopyField? {
        if secrets.count == 1 { return secrets[0] }
        return secrets.isEmpty && fields.count == 1 ? fields[0] : nil
    }

    private var items: some View {
        ForEach(fields) { field in
            Button { perform(field) } label: { Label(field.title, systemImage: field.symbol) }
        }
    }

    private func label(_ title: String, _ symbol: String, chevron: Bool = false) -> some View {
        HStack {
            Label(title, systemImage: symbol).fontWeight(.semibold)
            Spacer(minLength: 0)
            if chevron { Image(systemName: "chevron.up.chevron.down").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary) }
        }
        .contentShape(.rect)
    }
}
