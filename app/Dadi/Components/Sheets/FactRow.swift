import SwiftUI

/// One fact of a sheet: a quiet label at the left and its value at the right on a line 32 pt tall at least, or, when
/// `wrap`, the label (and its hint) over a value of up to two lines (four when `long`).
struct FactRow<Value: View>: View {
    let label: String
    var hint: String?
    var late = false
    var wrap = false
    var long = false
    @ViewBuilder let value: () -> Value

    var body: some View {
        Group {
            if wrap {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.x2) {
                        Text(label).foregroundStyle(.inkMuted)
                        if let hint { Text(hint).foregroundStyle(.inkFaint) }
                    }
                    valueView.lineLimit(long ? 4 : 2).font(.footnote.weight(.medium))
                }
                .padding(.vertical, Spacing.x1)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.x3) {
                    Text(label).foregroundStyle(.inkMuted)
                    Spacer(minLength: 8)
                    valueView.lineLimit(1).multilineTextAlignment(.trailing).fontWeight(.medium)
                    if let hint { Text(hint).foregroundStyle(.inkFaint).lineLimit(1) }
                }
                .frame(minHeight: 32)
            }
        }
        .font(.footnote)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var valueView: some View {
        value()
            .monospacedDigit()
            .foregroundStyle(late ? Color.lateInk : .ink)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: wrap)
    }
}

extension FactRow where Value == Text {
    /// A fact whose value is plain text.
    init(label: String, value: String, hint: String? = nil, late: Bool = false, wrap: Bool = false, long: Bool = false) {
        self.init(label: label, hint: hint, late: late, wrap: wrap, long: long) { Text(value) }
    }
}

/// An inset section: a 14 pt rounded soft sage card with 16 pt sides, a caps header and its content.
struct InsetCard<Content: View>: View {
    let title: String
    /// How many rows it holds, when that is a fact worth showing.
    var count: String?
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.x1) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.x2) {
                Text(title.uppercased()).font(.caption2.weight(.semibold)).tracking(1.6).foregroundStyle(.inkFaint)
                if let count { Text(count).font(.caption2).foregroundStyle(.inkFaint) }
            }
            .accessibilityAddTraits(.isHeader)
            content()
        }
        .padding(.horizontal, Spacing.x4)
        .padding(.vertical, Spacing.x3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.sage.opacity(0.1), in: .rect(cornerRadius: Radius.control, style: .continuous))
    }
}
