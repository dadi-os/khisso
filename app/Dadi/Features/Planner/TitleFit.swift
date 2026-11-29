import SwiftUI
import UIKit

/// How many lines a title may take so no word is ever broken mid-word, measured at the reader's Dynamic Type size.
enum TitleFit {
    /// `maxLines` while every word of `title` fits on a line `width` points wide set in `style` at `size`; otherwise 1,
    /// where the title truncates with a tail ellipsis instead of splitting a word.
    static func lines(_ title: String, width: CGFloat, style: UIFont.TextStyle = .footnote, weight: UIFont.Weight, size: DynamicTypeSize, maxLines: Int) -> Int {
        guard maxLines > 1 else { return 1 }
        let widest = title.split(separator: " ").map { ($0 as NSString).size(withAttributes: [.font: font(style, weight, size)]).width }.max() ?? 0
        return widest <= width ? maxLines : 1
    }

    /// How much taller a line of `style` is at `size` than at the default size, to scale a height measured for one line.
    static func lineScale(style: UIFont.TextStyle = .footnote, size: DynamicTypeSize) -> CGFloat {
        font(style, .regular, size).lineHeight / font(style, .regular, .large).lineHeight
    }

    private static func font(_ style: UIFont.TextStyle, _ weight: UIFont.Weight, _ size: DynamicTypeSize) -> UIFont {
        let base = UIFont.preferredFont(forTextStyle: style, compatibleWith: UITraitCollection(preferredContentSizeCategory: size.contentSizeCategory))
        return UIFont.systemFont(ofSize: base.pointSize, weight: weight)
    }
}

private extension DynamicTypeSize {
    var contentSizeCategory: UIContentSizeCategory {
        switch self {
        case .xSmall: .extraSmall
        case .small: .small
        case .medium: .medium
        case .large: .large
        case .xLarge: .extraLarge
        case .xxLarge: .extraExtraLarge
        case .xxxLarge: .extraExtraExtraLarge
        case .accessibility1: .accessibilityMedium
        case .accessibility2: .accessibilityLarge
        case .accessibility3: .accessibilityExtraLarge
        case .accessibility4: .accessibilityExtraExtraLarge
        case .accessibility5: .accessibilityExtraExtraExtraLarge
        @unknown default: .large
        }
    }
}
