import SwiftUI

/// A workspace's name being typed in place, in the card's own row (never a modal): its letter tile, then the field with the keyboard
/// up. Return keeps the name; leaving the field, or the keyboard going away, drops it.
struct WebNameRow: View {
    @Binding var text: String
    /// Keeps what was typed.
    let submit: () -> Void
    /// Drops it.
    let cancel: () -> Void

    @FocusState private var focused: Bool
    /// Whether the field has had focus yet: only losing it afterwards drops the name.
    @State private var gained = false

    var body: some View {
        HStack(spacing: Spacing.x3) {
            WebFavicon(name: text, size: 30, loaded: false) { nil }
            TextField("Workspace name", text: $text)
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
