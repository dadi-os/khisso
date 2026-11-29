import SwiftUI

/// One fact of a sheet as a system `LabeledContent` row: the label leading and its value trailing, or, when `wrap`, the
/// label (and its hint) over a value of up to two lines (four when `long`). A `late` value reads in the late colour.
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
                    labelText.foregroundStyle(.secondary).font(.subheadline)
                    valueView.lineLimit(long ? 4 : 2)
                }
            } else {
                LabeledContent {
                    valueView.lineLimit(1)
                } label: {
                    labelText
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var labelText: Text {
        guard let hint else { return Text(label) }
        return Text("\(label) ") + Text(hint).foregroundStyle(.tertiary)
    }

    private var valueView: some View {
        value()
            .monospacedDigit()
            .foregroundStyle(late ? AnyShapeStyle(Color.lateInk) : AnyShapeStyle(.secondary))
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

/// A sheet's titled block as a list section: its header (with how many rows it holds, when that is worth saying) over its
/// rows.
struct InsetCard<Content: View>: View {
    let title: String
    /// How many rows it holds, when that is a fact worth showing.
    var count: String?
    @ViewBuilder let content: () -> Content

    var body: some View {
        Section {
            content()
        } header: {
            if let count { Text("\(title) · \(count)") } else { Text(title) }
        }
    }
}
