import SwiftUI

/// The keys a shell needs that the phone's keyboard lacks, on one glass bar above it: Esc, Tab, Ctrl (held for the
/// next key, lit while held), the arrows, Paste, and a key that puts the keyboard away. Nine keys
/// share one line, so their labels stop growing at the extra-large text size.
struct TerminalKeyRow: View {
    let handle: TerminalHandle

    var body: some View {
        HStack(spacing: 0) {
            word("esc") { handle.press(.escape) }
            word("tab") { handle.press(.tab) }
            word("ctrl", lit: handle.control) { handle.toggleControl() }
                .accessibilityAddTraits(handle.control ? .isSelected : [])
            glyph("arrow.left", "Left") { handle.press(.left) }
            glyph("arrow.down", "Down") { handle.press(.down) }
            glyph("arrow.up", "Up") { handle.press(.up) }
            glyph("arrow.right", "Right") { handle.press(.right) }
            glyph("doc.on.clipboard", "Paste") { handle.paste() }
            glyph("keyboard.chevron.compact.down", "Hide keyboard") { handle.blur() }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .padding(.horizontal, Spacing.x1)
        .frame(height: 44)
        .glassEffect(.regular, in: .capsule)
        .padding(.horizontal, Spacing.x3)
        .padding(.bottom, Spacing.x2)
    }

    private func word(_ title: String, lit: Bool = false, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Text(title)
                .font(.footnote.monospaced().weight(.semibold))
                .foregroundStyle(lit ? Color.bone : Color.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, minHeight: 32)
                .background(lit ? Color.sageDeep : .clear, in: .capsule)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("key-\(title)")
    }

    private func glyph(_ symbol: String, _ label: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Image(systemName: symbol)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.ink)
                .frame(maxWidth: .infinity, minHeight: 32)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(symbol.hasPrefix("arrow") ? .enabled : .disabled)
        .accessibilityLabel(label)
        .accessibilityIdentifier("key-\(label.lowercased().replacingOccurrences(of: " ", with: "-"))")
    }
}
