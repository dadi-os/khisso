import SwiftMath
import UIKit

/// MathImage typesets TeX into a picture once per size, with how far it hangs below the baseline, so math sits in a line of
/// text or on its own at a size known before it is drawn. The picture is a template: it takes the text's colour.
@MainActor
enum MathImage {
    /// A typeset expression.
    struct Drawn {
        let image: UIImage
        /// How far the expression reaches below the baseline.
        let descent: CGFloat
    }

    private static var kept: [String: Drawn] = [:]

    /// `tex` typeset at `size` points, as display math or in a line's style; nil when it is not TeX this typesetter reads.
    static func drawn(_ tex: String, size: CGFloat, display: Bool) -> Drawn? {
        let key = "\(display)|\(size)|\(tex)"
        if let hit = kept[key] { return hit }
        let label = MTMathUILabel()
        label.fontSize = size
        label.labelMode = display ? .display : .text
        label.latex = tex
        label.frame = CGRect(origin: .zero, size: label.intrinsicContentSize)
        label.layoutIfNeeded()
        guard label.error == nil, let image = MTMathImage(latex: tex, fontSize: size, textColor: .black, labelMode: display ? .display : .text, textAlignment: .left).asImage().1 else { return nil }
        let drawn = Drawn(image: image.withRenderingMode(.alwaysTemplate), descent: label.displayList?.descent ?? 0)
        if kept.count > 400 { kept.removeAll(keepingCapacity: true) }
        kept[key] = drawn
        return drawn
    }
}
