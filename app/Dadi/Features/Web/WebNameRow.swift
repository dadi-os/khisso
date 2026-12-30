import SwiftUI

/// A workspace's or a folder's name being typed in place, in the card's own row (never a modal): its letter tile or
/// symbol, then the field with the keyboard up. Return keeps the name; leaving the field, or the keyboard going away, drops it.
struct WebNameRow: View {
    @Binding var text: String
    /// What the empty field says.
    var prompt = "Workspace name"
    /// The symbol in place of the name's letter tile; nil draws the tile.
    var symbol: String?
    /// Keeps what was typed.
    let submit: () -> Void
    /// Drops it.
    let cancel: () -> Void

    @FocusState private var focused: Bool
    /// Whether the field has had focus yet: only losing it afterwards drops the name.
    @State private var gained = false

    var body: some View {
        HStack(spacing: Spacing.x3) {
            if let symbol {
                Image(systemName: symbol).font(.subheadline.weight(.medium)).foregroundStyle(Color.sageDeep).frame(width: 32, height: 32)
            } else {
                WebFavicon(name: text, size: 30, loaded: false) { nil }
            }
            TextField(prompt, text: $text)
                .focused($focused)
                .font(.subheadline.weight(.semibold))
                .textInputAutocapitalization(.words)
                .submitLabel(.done)
                .onSubmit(submit)
                .onChange(of: focused) { _, now in
                    if now { gained = true } else if gained { cancel() }
                }
        }
        .padding(.vertical, Spacing.x3)
        .padding(.horizontal, Spacing.x4)
        .onAppear { focused = true }
        .accessibilityIdentifier("web-name")
    }
}
