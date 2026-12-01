import SwiftUI

/// dadi's type is Apple's text styles, so every size follows Dynamic Type. They carry thaali's scale (11, 12, 13, 14/15, 16,
/// 17, 20, 22, 28, 34 pt at the default size):
///
/// | Style | Role |
/// | --- | --- |
/// | `caption2` | times, counts, small marks |
/// | `caption` | secondary lines, tags, grid text |
/// | `footnote` | rows' detail lines, sheet facts |
/// | `subheadline` | row titles, buttons, drawer rows |
/// | `callout` | field text, short statements |
/// | `body` | message text, composer |
/// | `title3`, `title2`, `title` | sheet and page headings |
/// | `largeTitle` | a lone glyph on a status page |
///
/// A fixed `.font(.system(size:))` is not used outside this file; `Font.fitted` is for text that must follow a frame.
extension Font {
    /// The દાદી wordmark and other Gujarati display text, in the bundled Noto Sans Gujarati.
    static func wordmark(_ size: CGFloat, weight: Font.Weight = .medium) -> Font {
        .custom("Noto Sans Gujarati", fixedSize: size).weight(weight)
    }

    /// Text that scales with the frame it sits in rather than with Dynamic Type: a letter in an icon, a figure in a ring, the
    /// miniature text of a live browser or terminal thumbnail.
    static func fitted(_ size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default) -> Font {
        .system(size: size, weight: weight, design: design)
    }
}

/// The type roles every page shares, so a section, a row's second line and an age read the same on Agents, System, Chaavi,
/// Ghar and the popovers. There is one section role (`SectionHeader`); each token is a Dynamic Type text style.
///
/// | Role | Token | Colour |
/// | --- | --- | --- |
/// | A section's title ("Idle", "All items", "Modules") | `sectionTitle` (`sectionTitleCompact` on a popover's card) | primary |
/// | Its count or summary beside it ("19", "All healthy") | `sectionCount` (`sectionCountCompact`) | secondary |
/// | A row's second line (what it is for, when it runs) | `subtext` | inkMuted |
/// | The quietest words (an age, a hint) | `meta` | inkFaint |
extension Font {
    /// A section's title: bold title 2.
    static let sectionTitle = Font.title2.weight(.bold)
    /// The count or summary beside a section title, in the same size, semibold.
    static let sectionCount = Font.title2.weight(.semibold)
    /// A section's title on a popover's card: one style smaller, bold title 3.
    static let sectionTitleCompact = Font.title3.weight(.bold)
    /// The count or summary beside a compact section title.
    static let sectionCountCompact = Font.title3.weight(.semibold)
    /// A row's second line.
    static let subtext = Font.footnote
    /// Ages, counts beside a label and hints.
    static let meta = Font.caption2
}

extension View {
    /// Holds dense layouts (the Day and Week grids, the dock) to at most the second accessibility size, where their fixed
    /// rows and columns stop fitting; everything else follows Dynamic Type without a limit.
    func denseDynamicType() -> some View {
        dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }
}

/// Where Noto Sans Gujarati's ink sits in its line box, which is centered
/// 0.244 em above the baseline. Measured with CoreText: દાદી's ink, with its
/// tall ી, is centered 0.199 em above that, and a lone દ 0.0525 em above it.
enum GujaratiInk {
    case word
    case letter

    /// How far the ink's center sits above the line box's, per point of size.
    var lift: CGFloat {
        switch self {
        case .word: 0.199
        case .letter: 0.0525
        }
    }
}

extension View {
    /// Moves Gujarati text set at `size` down so its ink, not its line box, is
    /// what's centered.
    func inkCentered(_ ink: GujaratiInk, size: CGFloat) -> some View {
        offset(y: ink.lift * size)
    }
}
