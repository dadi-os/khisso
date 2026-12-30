import UIKit

/// GlyphImage draws a link's symbol into a plain picture of one height for every symbol, once per size. A symbol set
/// straight into a line brings its own line metrics, and a tall one (a page) had the line's descenders cut off.
@MainActor
enum GlyphImage {
    private static var kept: [String: UIImage] = [:]

    /// `symbol` at `size` points as a template picture, which takes the text's colour.
    static func drawn(_ symbol: String, size: CGFloat) -> UIImage? {
        let key = "\(size)|\(symbol)"
        if let hit = kept[key] { return hit }
        guard let source = UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: size))?.withTintColor(.black, renderingMode: .alwaysOriginal) else { return nil }
        let box = CGSize(width: ceil(source.size.width), height: ceil(size * 1.15))
        let scale = min(1, box.height / source.size.height)
        let fitted = CGSize(width: source.size.width * scale, height: source.size.height * scale)
        let image = UIGraphicsImageRenderer(size: box).image { _ in
            source.draw(in: CGRect(x: (box.width - fitted.width) / 2, y: (box.height - fitted.height) / 2, width: fitted.width, height: fitted.height))
        }.withRenderingMode(.alwaysTemplate)
        kept[key] = image
        return image
    }
}
