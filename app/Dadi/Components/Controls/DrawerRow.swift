import SwiftUI

/// One row of a drawer: an optional symbol, a title and an optional trailing value, at least 44 pt tall. The row for the page
/// shown is set apart either by a soft sage fill (`fill`) or, for the quieter Planner drawer, by sage ink and weight alone.
struct DrawerRow: View {
    /// How the current row is set apart.
    enum Emphasis {
        case fill, weight
    }

    let title: String
    var symbol: String?
    /// Drawn in the symbol's place when there is no symbol, such as an agent's state dot.
    var leading: AnyView?
    var detail: String?
    /// Whether the page the row leads to is the one shown.
    let current: Bool
    var emphasis: Emphasis = .fill
    /// Runs when the row is tapped.
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: Spacing.x3) {
                if let symbol {
                    Image(systemName: symbol)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(emphasis == .fill || current ? Color.sageDeep : .inkMuted)
                        .frame(width: 24)
                } else if let leading {
                    leading.frame(width: 24)
                }
                Text(title)
                    .font(emphasis == .fill ? .subheadline.weight(.semibold) : .body.weight(current ? .semibold : .regular))
                    .foregroundStyle(.ink)
                    .lineLimit(1)
                Spacer(minLength: 8)
                if let detail {
                    Text(detail).font(.subheadline.monospacedDigit()).foregroundStyle(.inkMuted).contentTransition(.numericText())
                }
            }
            .padding(.horizontal, emphasis == .fill ? Spacing.x2 : Spacing.x2)
            .frame(minHeight: 44)
            .background(emphasis == .fill && current ? Color.sage.opacity(0.16) : .clear, in: .rect(cornerRadius: Radius.card, style: .continuous))
            .contentShape(.rect(cornerRadius: Radius.card, style: .continuous))
            .animation(Motion.snap, value: current)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(current ? .isSelected : [])
    }
}
