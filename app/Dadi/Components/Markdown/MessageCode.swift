import SwiftUI

/// A block of code: its language and a copy button over the code in its colours, which scrolls sideways rather than wrap.
struct MessageCode: View {
    let code: String
    let language: String?
    let colored: CodeColors.Pair?
    /// True in a small place (a charter, a reminder), where the code is set a size down.
    let compact: Bool
    /// Words being searched for, washed where they stand.
    var query = ""
    /// Which occurrence in the code is the match the search is on, if one is.
    var current: Int?

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(language ?? "").font(.caption.weight(.medium)).foregroundStyle(.inkMuted)
                Spacer(minLength: Spacing.x2)
                Button {
                    UIPasteboard.general.string = code
                    Health.shared.say("Copied")
                } label: {
                    Image(systemName: "square.on.square").font(.caption).foregroundStyle(.inkMuted).frame(width: 32, height: 28)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Copy code")
            }
            .padding(.leading, Spacing.x3)
            ScrollView(.horizontal) {
                Text(FindMatch.washed(colored.map { scheme == .dark ? $0.dark : $0.light } ?? AttributedString(code), query, current: current))
                    .font(compact ? .caption.monospaced() : .callout.monospaced())
                    .typesettingLanguage(.explicit(Locale.Language(identifier: MessageBlock.codeLanguage)))
                    .lineSpacing(3)
                    .padding(.horizontal, Spacing.x3)
                    .padding(.bottom, Spacing.x3)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.boneRaised, in: .rect(cornerRadius: Radius.chip, style: .continuous))
    }
}
