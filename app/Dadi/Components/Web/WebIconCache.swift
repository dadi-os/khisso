import ImageIO
import UIKit

/// WebIconCache holds the browser's tab icons already decoded and shrunk, so no icon is turned from bytes into a picture in a view's
/// body or on the main thread: the first read decodes it on a background thread to one small size, every later one is a lookup.
enum WebIconCache {
    /// A decoded icon and whether it is a dark glyph on a clear ground (a black wordmark), which the dark tile cannot show.
    struct Icon: @unchecked Sendable {
        let image: UIImage
        let isDark: Bool
    }

    /// Mean luminance (0 to 1) of an icon's opaque pixels below which a glyph is too dark to read on a dark tile.
    static let darkBelow = 0.32
    /// The share of an icon's pixels that are opaque above which it brings its own ground (a filled square), so it needs no help.
    static let filledAbove = 0.85

    /// The side, in pixels, every cached icon is cut down to (the largest tile, 52 pt, at 3x).
    static let maxPixel: CGFloat = 156

    nonisolated(unsafe) private static let images = NSCache<NSString, UIImage>()
    nonisolated(unsafe) private static let tones = NSCache<NSString, NSNumber>()

    /// The decoded icon held under `key`, if it was read before.
    static func cached(_ key: String) -> Icon? {
        guard let image = images.object(forKey: key as NSString) else { return nil }
        return Icon(image: image, isDark: tones.object(forKey: key as NSString)?.boolValue ?? false)
    }

    /// Decodes `data` off the main thread to `maxPixel`, keeps it under `key` when there is one, and returns it; nil when the bytes
    /// are not a picture ImageIO draws (an SVG is not).
    static func decode(_ data: Data, key: String?) async -> Icon? {
        let made = await Task.detached(priority: .utility) { () -> Icon? in
            guard let image = downsample(data) else { return nil }
            return Icon(image: image, isDark: image.cgImage.map(looksDark) ?? false)
        }.value
        if let made, let key {
            images.setObject(made.image, forKey: key as NSString)
            tones.setObject(NSNumber(value: made.isDark), forKey: key as NSString)
        }
        return made
    }

    /// Whether `rgba` (premultiplied, four bytes a pixel) is a dark glyph on a clear ground: the mean luminance of its opaque pixels is
    /// low and it does not fill its square. Full-colour icons, light glyphs and filled squares are not dark.
    nonisolated static func isDarkGlyph(_ rgba: [UInt8]) -> Bool {
        let total = rgba.count / 4
        var opaque = 0
        var sum = 0.0
        for at in 0..<total where rgba[at * 4 + 3] >= 128 {
            let alpha = Double(rgba[at * 4 + 3]) / 255
            opaque += 1
            sum += (0.2126 * Double(rgba[at * 4]) + 0.7152 * Double(rgba[at * 4 + 1]) + 0.0722 * Double(rgba[at * 4 + 2])) / 255 / alpha
        }
        return opaque > 0 && Double(opaque) / Double(total) <= filledAbove && sum / Double(opaque) < darkBelow
    }

    private nonisolated static func looksDark(_ image: CGImage) -> Bool {
        let side = 32
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let drew = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        return drew && isDarkGlyph(pixels)
    }

    private nonisolated static func downsample(_ data: Data) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary).map { UIImage(cgImage: $0) }
    }
}
