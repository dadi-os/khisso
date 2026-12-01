import SwiftUI

/// NewItemFieldRow is one labelled field of a new item's form, a row of a popover card: its label in the subtext role over
/// the field, a secret typed into a secure field with an eye that shows it, the keyboard and text handling its kind wants,
/// and Chaavi's objection under it in the danger colour while the value cannot be saved.
struct NewItemFieldRow: View {
    let label: String
    @Binding var value: String
    /// Typed into a secure field until its eye shows it.
    var secret = false
    var input = NewItemField.Input.text
    /// Why the value cannot be saved, shown under it.
    var problem: String?

    @State private var showing = false

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.x1) {
            Text(label).font(.subtext).foregroundStyle(.inkMuted).accessibilityHidden(true)
            HStack(alignment: .firstTextBaseline, spacing: Spacing.x2) {
                field
                    .accessibilityLabel(label)
                if secret {
                    Button { showing.toggle() } label: {
                        Image(systemName: showing ? "eye.slash" : "eye").foregroundStyle(.sageDeep)
                    }
                    .buttonStyle(.plain)
                    .frame(minWidth: 44, minHeight: 32)
                    .accessibilityLabel(showing ? "Hide \(label)" : "Show \(label)")
                }
            }
            if let problem { Text(problem).font(.meta).foregroundStyle(.danger) }
        }
        .padding(.vertical, Spacing.x3)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var field: some View {
        Group {
            if secret && !showing {
                SecureField("", text: $value)
            } else if input == .multiline {
                TextField("", text: $value, axis: .vertical).lineLimit(3...10)
            } else {
                TextField("", text: $value)
            }
        }
        .font(secret || input == .multiline || input == .number ? .body.monospaced() : .body)
        .foregroundStyle(.ink)
        .keyboardType(keyboard)
        .textContentType(content)
        .textInputAutocapitalization(input == .name ? .words : input == .text ? .sentences : .never)
        .autocorrectionDisabled(input != .text)
    }

    private var keyboard: UIKeyboardType {
        switch input {
        case .number: .numbersAndPunctuation
        case .email: .emailAddress
        case .url: .URL
        case .phone: .phonePad
        default: .default
        }
    }

    private var content: UITextContentType? {
        switch input {
        case .email: .emailAddress
        case .url: .URL
        case .phone: .telephoneNumber
        case .name: .name
        default: nil
        }
    }
}
