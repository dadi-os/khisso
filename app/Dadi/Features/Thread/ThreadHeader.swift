import SwiftUI

/// The thread's title, as thaali's header draws it: one small line with the agent's name, no status
/// sentence, in a glass capsule beside the system's back and menu buttons (the bar fades the messages under all three); the
/// pill opens the agent's sheet. It is a tap on a plain view rather than a `Button`: as the principal toolbar item a button
/// gets the system's title treatment, a small chevron beside the name, which the owner did not want.
struct ThreadHeader: View {
    let agentId: String
    /// Opens the agent's sheet.
    let open: () -> Void

    @Environment(ThreadsStore.self) private var threads

    var body: some View {
        let name = threads.name(of: agentId), note = Health.shared.note
        Text(note ?? name)
            .contentTransition(.opacity)
            .font(.body.weight(.semibold))
            .foregroundStyle(note == nil ? Color.ink : Color.inkMuted)
            .lineLimit(1)
            .padding(.vertical, Spacing.x2)
            .padding(.horizontal, Spacing.x5)
        .frame(maxWidth: 290)
        .dadiAnimation(Motion.fast, value: note)
        .frostedBacking(.capsule)
        .glassEffect(.regular.interactive(), in: .capsule)
        .contentShape(.capsule)
        .onTapGesture(perform: open)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { open() }
        .accessibilityLabel(name)
        .accessibilityHint("Opens the agent's details")
        .accessibilityIdentifier("thread-header")
    }
}
