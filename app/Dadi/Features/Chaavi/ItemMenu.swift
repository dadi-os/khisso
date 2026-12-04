import Foundation

/// ItemMenu is an item's hold menu in the list, for a HoldCell: its copy actions (the same smart copy the sheet has: each
/// secret it holds, its code, its username), reveal for a password, open site, star and delete. Every secret still asks for
/// Face ID.
enum ItemMenu {
    /// The menu's sections for `item`.
    @MainActor static func sections(_ item: ChaaviItem, perform: @escaping (ChaaviCopyField) -> Void, reveal: @escaping () -> Void, openSite: @escaping (URL) -> Void, toggleFavorite: @escaping () -> Void, delete: @escaping () -> Void) -> [[HoldItem]] {
        var actions: [HoldItem] = []
        if item.login?.hasPassword == true { actions.append(HoldItem(title: "Reveal password", symbol: "eye", perform: reveal)) }
        if let host = item.host, let url = URL(string: "https://\(host)") { actions.append(HoldItem(title: "Open \(host)", symbol: "safari") { openSite(url) }) }
        actions.append(HoldItem(title: item.favorite ? "Remove from favorites" : "Add to favorites", symbol: item.favorite ? "star.slash" : "star", perform: toggleFavorite))
        return [
            item.copyFields.map { field in HoldItem(title: "Copy \(field.title.lowercased())", symbol: field.symbol) { perform(field) } },
            actions,
            [HoldItem(title: "Delete", symbol: "trash", destructive: true, perform: delete)],
        ]
    }
}
