import ImageIO
import UIKit

/// WebIconCache holds the browser's tab icons already decoded and shrunk, so no icon is turned from bytes into a picture in a view's
/// body or on the main thread: the first read decodes it on a background thread to one small size, every later one is a lookup.
enum WebIconCache {
    /// The side, in pixels, every cached icon is cut down to (the largest tile, 52 pt, at 3x).
    static let maxPixel: CGFloat = 156

    nonisolated(unsafe) private static let images = NSCache<NSString, UIImage>()

    /// The decoded icon held under `key`, if it was read before.
    static func cached(_ key: String) -> UIImage? { images.object(forKey: key as NSString) }

    /// Decodes `data` off the main thread to `maxPixel`, keeps it under `key` when there is one, and returns it; nil when the bytes
    /// are not a picture ImageIO draws (an SVG is not).
    static func decode(_ data: Data, key: String?) async -> UIImage? {
        let made = await Task.detached(priority: .utility) { Box(image: downsample(data)) }.value
        if let image = made.image, let key { images.setObject(image, forKey: key as NSString) }
        return made.image
    }

    private struct Box: @unchecked Sendable {
        let image: UIImage?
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
