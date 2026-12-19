import SwiftUI
import UIKit

/// WebFavicon is a tab's icon at `size`: the picture Nas holds for the page, read through `load`, and until there is one (or
/// when it cannot be drawn, as an SVG cannot) the first letter of its name on the field's quiet fill.
struct WebFavicon: View {
    /// The name whose first letter stands in for a missing icon.
    let name: String
    var size: CGFloat = 32
    /// False draws the tile desaturated and dimmed: a tab whose page is not loaded on this phone.
    var loaded = true
    /// Reads the icon's bytes; nil when the tab has none.
    let load: () async -> Data?

    @State private var image: UIImage?

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image).resizable().scaledToFit().padding(size * 0.18)
            } else {
                Text(String(name.first(where: \.isLetter) ?? "·").uppercased())
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.inkMuted)
            }
        }
        .frame(width: size, height: size)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: size * 0.3, style: .continuous))
        .saturation(loaded ? 1 : 0)
        .opacity(loaded ? 1 : 0.45)
        .animation(Motion.settle, value: loaded)
        .task { image = await load().flatMap(UIImage.init(data:)) }
        .accessibilityHidden(true)
    }
}
