import SwiftUI

/// How an `Expandable` reads: a `card` at body size (a wake, a charter, a group of tasks); a `row` as a compact line (a tool
/// call, a thought).
enum ExpandableLook {
    case card
    case row
}

/// The one disclosure of the app: a system `DisclosureGroup` whose label is a title, a quieter secondary line and a trailing
/// value, opening inline to its content. A `card` (a wake, a charter, a group of tasks) reads at body size, a `row` (a tool
/// call, a thought) at caption size; a failed card (`late`) reads in the late colour.
struct Expandable<Title: View, Secondary: View, Trailing: View, Content: View>: View {
    @Binding var isOpen: Bool
    var look: ExpandableLook = .card
    /// A card that needs attention, such as a failed wake, reads in the late colour.
    var late = false
    /// An SF Symbol before the title, as a folder row has.
    var icon: String?
    @ViewBuilder let title: () -> Title
    @ViewBuilder let secondary: () -> Secondary
    @ViewBuilder let trailing: () -> Trailing
    @ViewBuilder let content: () -> Content

    private var card: Bool { look == .card }

    var body: some View {
        DisclosureGroup(isExpanded: $isOpen) {
            content()
                .frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.x2) {
                if let icon {
                    Image(systemName: icon).foregroundStyle(.tint)
                }
                VStack(alignment: .leading, spacing: 2) {
                    title()
                        .font(card ? .subheadline.weight(.semibold) : .caption)
                        .foregroundStyle(late ? AnyShapeStyle(Color.lateInk) : AnyShapeStyle(.primary))
                        .multilineTextAlignment(.leading)
                    secondary()
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                trailing()
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityValue(isOpen ? "Expanded" : "Collapsed")
    }
}

extension Expandable where Secondary == EmptyView, Trailing == EmptyView {
    /// An expandable with a title and content only.
    init(isOpen: Binding<Bool>, look: ExpandableLook = .card, late: Bool = false, icon: String? = nil, @ViewBuilder title: @escaping () -> Title, @ViewBuilder content: @escaping () -> Content) {
        self.init(isOpen: isOpen, look: look, late: late, icon: icon, title: title, secondary: { EmptyView() }, trailing: { EmptyView() }, content: content)
    }
}

extension Expandable where Secondary == EmptyView {
    /// An expandable with a title and a trailing value.
    init(isOpen: Binding<Bool>, look: ExpandableLook = .card, late: Bool = false, icon: String? = nil, @ViewBuilder title: @escaping () -> Title, @ViewBuilder trailing: @escaping () -> Trailing, @ViewBuilder content: @escaping () -> Content) {
        self.init(isOpen: isOpen, look: look, late: late, icon: icon, title: title, secondary: { EmptyView() }, trailing: trailing, content: content)
    }
}
