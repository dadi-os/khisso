import SwiftUI
import UIKit

/// WebFavicon is a tab's icon at `size`. A loaded tab (its page committed on this phone, or an agent's live tab) shows the site's
/// icon in full colour once it has been read and decoded off the main thread, fading in over the letter; an unloaded tab shows no
/// site icon at all, only the neutral tile with the first letter of its name, so the icon is the one sign a page is loaded here.
struct WebFavicon: View {
    /// The name whose first letter is the tile's letter.
    let name: String
    var size: CGFloat = 32
    /// True once the tab is loaded: only then is the site's icon read and drawn.
    var loaded = true
    /// Names the icon in the decoded-image cache (its path on Nas); nil skips the cache.
    var key: String?
    /// Reads the icon's bytes; nil when the tab has none.
    let load: () async -> Data?

    @State private var icon: WebIconCache.Icon?
    @Environment(\.colorScheme) private var scheme

    init(name: String, size: CGFloat = 32, loaded: Bool = true, key: String? = nil, load: @escaping () async -> Data?) {
        (self.name, self.size, self.loaded, self.key, self.load) = (name, size, loaded, key, load)
        _icon = State(initialValue: loaded ? key.flatMap(WebIconCache.cached) : nil)
    }

    private var shown: WebIconCache.Icon? { loaded ? icon : nil }

    /// The tile's ground: a near-black mark gets a light tile in dark mode, where it would otherwise vanish.
    private var ground: AnyShapeStyle {
        scheme == .dark && shown?.isDark == true ? AnyShapeStyle(Color.white.opacity(0.9)) : AnyShapeStyle(.quaternary.opacity(0.5))
    }

    /// The letter a name's tile shows: its first letter, capitalised.
    static func letter(of name: String) -> String { String(name.first(where: \.isLetter) ?? "·").uppercased() }

    var body: some View {
        ZStack {
            if let shown {
                Image(uiImage: shown.image).resizable().scaledToFit().padding(size * 0.18).transition(.opacity)
            } else {
                Text(Self.letter(of: name))
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.inkMuted)
                    .transition(.opacity)
            }
        }
        .frame(width: size, height: size)
        .background(ground, in: .rect(cornerRadius: size * 0.3, style: .continuous))
        .dadiAnimation(Motion.fast, value: shown == nil)
        .task(id: loaded) {
            guard loaded, icon == nil, let data = await load() else { return }
            icon = await WebIconCache.decode(data, key: key)
        }
        .accessibilityHidden(true)
    }
}
