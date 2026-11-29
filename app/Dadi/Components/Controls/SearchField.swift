import SwiftUI

/// A glass search field with a magnifier and a clear button once there is text. A tap anywhere on the capsule, not only on the
/// text line, brings up the keyboard. The caller sets its outer padding.
struct SearchField: View {
    let prompt: String
    @Binding var text: String

    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: Spacing.x2) {
            Image(systemName: "magnifyingglass").font(.subheadline.weight(.semibold)).foregroundStyle(.inkFaint)
            TextField(prompt, text: $text)
                .textFieldStyle(.plain)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($focused)
            if !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.inkFaint) }
                    .buttonStyle(.plain)
                    .frame(width: 44, height: 44)
                    .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, Spacing.x3)
        .frame(minHeight: 52)
        .contentShape(.capsule)
        .onTapGesture { focused = true }
        .glassEffect(.regular, in: .capsule)
    }
}
