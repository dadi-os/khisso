import SwiftUI

/// PopoverFact is one fact of a popover (the agent sheet, a reminder, a helper task) as Thaali's popover lays it out (`KeyValue`): the label in muted type and the
/// value trailing on one line, its hint after it in fainter type; a `wrap` fact sets the label and hint over a value of up to
/// two lines (four when `long`). At accessibility sizes every fact stacks so nothing is cut.
struct PopoverFact<Value: View>: View {
    let label: String
    /// A quiet second fact ("3m ago"); VoiceOver reads its ages in words.
    var hint: String?
    /// The value is words and may take two lines under its label.
    var wrap = false
    /// The value is a message and may take four lines.
    var long = false
    @ViewBuilder let value: () -> Value

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            if wrap || typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.x2) {
                        labelText
                        hintText
                    }
                    value()
                        .font(.subheadline)
                        .foregroundStyle(.ink)
                        .lineLimit(wrap ? (long ? 4 : 2) : nil)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, Spacing.x1)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.x3) {
                    labelText.layoutPriority(1)
                    Spacer(minLength: 0)
                    value().font(.subheadline).foregroundStyle(.ink).lineLimit(1)
                    hintText
                }
                .frame(minHeight: 32)
            }
        }
        .monospacedDigit()
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var labelText: some View {
        Text(label).font(.subheadline).foregroundStyle(.inkMuted).lineLimit(1)
    }

    @ViewBuilder
    private var hintText: some View {
        if let hint { Text(hint).font(.footnote).foregroundStyle(.inkFaint).lineLimit(1).spokenAges(hint) }
    }
}
