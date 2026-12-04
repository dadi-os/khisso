import SwiftUI

/// ItemField is one field of a vault item's popover: its label small over its value, and a copy button at the trailing edge.
/// A secret shows dots until a tap on them, or on the eye beside them, reveals it, and a second tap on the eye hides it
/// again. Copying turns the button's glyph into a check for a moment with a success haptic, in place; nothing else appears.
struct ItemField<Value: View>: View {
    let label: String
    /// Whether the value is a secret that is hidden until revealed.
    var secret = false
    /// Whether the secret is showing now.
    var revealed = false
    /// Reveals or hides the secret; nil for a value in the clear.
    var toggle: (() -> Void)?
    /// Puts the value on the clipboard, answering whether it got there; nil when the field cannot be copied.
    var copy: (() async -> Bool)?
    @ViewBuilder let value: () -> Value

    @State private var copied = false
    @State private var copies = 0

    var body: some View {
        HStack(alignment: .center, spacing: Spacing.x2) {
            VStack(alignment: .leading, spacing: 2) {
                Text(label).font(.caption).foregroundStyle(.inkMuted)
                if secret && !revealed, let toggle {
                    Button(action: toggle) {
                        Text("••••••••").font(.body.monospaced()).foregroundStyle(.ink)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(label), hidden")
                    .accessibilityHint("Reveals it")
                } else {
                    value().font(secret ? .body.monospaced() : .body).foregroundStyle(.ink).textSelection(.enabled)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if secret, let toggle {
                Button(action: toggle) {
                    Image(systemName: revealed ? "eye.slash" : "eye").frame(width: 36, height: 36).contentShape(.circle)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.sageDeep)
                .accessibilityLabel(revealed ? "Hide \(label.lowercased())" : "Reveal \(label.lowercased())")
            }
            if let copy {
                Button {
                    Task {
                        guard await copy() else { return }
                        copies += 1
                        withAnimation(Motion.snap) { copied = true }
                        try? await Task.sleep(for: .seconds(1.2))
                        withAnimation(Motion.snap) { copied = false }
                    }
                } label: {
                    Image(systemName: copied ? "checkmark" : "doc.on.doc")
                        .contentTransition(.symbolEffect(.replace))
                        .foregroundStyle(.sageDeep)
                        .frame(minWidth: 20, minHeight: 20)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .accessibilityLabel(copied ? "\(label) copied" : "Copy \(label.lowercased())")
            }
        }
        .padding(.vertical, Spacing.x2)
        .frame(minHeight: 52)
        .sensoryFeedback(.success, trigger: copies)
    }
}
