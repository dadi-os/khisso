import SwiftUI

/// ThreadDockBar is a thread's bar in the dock's accessory, drawn as Talk to Dadi's bar is (without the mark): "Message
/// <agent>…", or the start of the draft; where the bar is too narrow for the agent's name (the tab bar collapsed, the bar
/// inline beside its tab button) it says "Message…"; a tap opens the thread's floating composer with the keyboard.
struct ThreadDockBar: View {
    let name: String
    let draft: ThreadDraft
    /// False while dadi is out of reach.
    let online: Bool

    var body: some View {
        Button { draft.focusing = true } label: {
            HStack(spacing: Spacing.x2) {
                ViewThatFits(in: .horizontal) {
                    Text(draft.text.isEmpty ? "Message \(name)\u{2026}" : draft.text).lineLimit(1)
                    Text(draft.text.isEmpty ? "Message\u{2026}" : draft.text)
                }
                    .font(.body)
                    .foregroundStyle(online ? (draft.text.isEmpty ? Color.inkMuted : .ink) : .inkFaint)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: Spacing.x2)
            }
            .padding(.leading, Spacing.x3)
            .padding(.trailing, Spacing.x4)
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .disabled(!online)
        .opacity(online ? 1 : 0.6)
        .accessibilityLabel(draft.text.isEmpty ? "Message \(name)" : draft.text)
        .accessibilityHint(online ? "Opens the message field" : "")
    }
}
