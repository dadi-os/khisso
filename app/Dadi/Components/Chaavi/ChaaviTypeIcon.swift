import SwiftUI

/// ChaaviTypeIcon is the one table from a vault item's type to its SF Symbol, for every type Chaavi stores (`ItemType::ALL`):
/// the list rows, the item sheet, search, the kind filter, the new item picker and the tab all read it, and
/// `ChaaviTypeIconTests` fails if a type is unmapped or a symbol does not exist in iOS. Thaali's `TYPE_META` icons carry the
/// same meanings (login a browser, card a card, bank account a bank, license an ID card, and so on).
enum ChaaviTypeIcon {
    /// The symbol drawn for a type the table does not know, which the test forbids; a dashed square, so a gap shows.
    static let unknown = "square.dashed"

    /// The vault as a whole: the Chaavi tab and the "All items" filter.
    static let vault = "key.horizontal"

    /// Every Chaavi item type with its symbol.
    static let symbols: [String: String] = [
        "login": "globe",
        "note": "note.text",
        "card": "creditcard",
        "identity": "person.crop.circle",
        "sshKey": "key",
        "bankAccount": "building.columns",
        "driversLicense": "person.text.rectangle",
        "passport": "text.book.closed",
    ]

    /// The SF Symbol for `type`.
    static func symbol(_ type: String) -> String { symbols[type] ?? unknown }
}

/// ChaaviTypeTile shows an item's type: its symbol in a fixed square frame half the tile's side, centred, so every symbol keeps the
/// same inset at every size, on a continuous rounded square (36 percent corners, the shape of an agent's tile).
///
/// It is a flat sage-tinted tile, not AgentTile's glass orb: the orb is the app's avatar for an agent, who can act, and a
/// vault page repeats the tile on every row, where a refracting glass layer per row costs scrolling and would make a
/// password look like a person. The tint and hairline come from the same sage as the orb.
struct ChaaviTypeTile: View {
    /// The item's type (`ChaaviItem.type`).
    let type: String
    @ScaledMetric private var size: CGFloat

    @Environment(\.colorScheme) private var scheme

    /// A tile for `type` that is `size` pt at the default text size and grows with Dynamic Type.
    init(type: String, size: CGFloat = 40) {
        self.type = type
        _size = ScaledMetric(wrappedValue: size, relativeTo: .body)
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: AgentTile.corner(size), style: .continuous)
        let dark = scheme == .dark
        shape
            .fill(Color.sage.opacity(dark ? 0.22 : 0.20))
            .overlay { shape.strokeBorder(Color.sageDeep.opacity(dark ? 0.35 : 0.18), lineWidth: 0.5) }
            .overlay {
                Image(systemName: ChaaviTypeIcon.symbol(type))
                    .resizable()
                    .fontWeight(.semibold)
                    .scaledToFit()
                    .frame(width: size * 0.5, height: size * 0.5)
                    .foregroundStyle(dark ? Color.sage : Color.sageDeep)
            }
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}
