import SwiftUI

/// The round checkbox, as Reminders draws it: an empty circle that becomes a filled check in the tint when the task is done,
/// with the system's symbol replace.
struct CheckCircle: View {
    /// Whether the task is done.
    let done: Bool

    var body: some View {
        Image(systemName: done ? "checkmark.circle.fill" : "circle")
            .font(.title3)
            .foregroundStyle(done ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
            .contentTransition(.symbolEffect(.replace))
            .accessibilityHidden(true)
    }
}
