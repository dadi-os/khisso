import SwiftUI

/// An item's press-and-hold menu: its copy actions (the same smart copy the sheet has: each secret it holds, its code, its
/// username), reveal for a password, open site, star and delete. Every secret still asks for Face ID. Built, not polished.
struct ItemMenu: View {
    let item: ChaaviItem
    let perform: (ChaaviCopyField) -> Void
    /// Opens the item with its password revealed (after Face ID).
    let reveal: () -> Void
    let openSite: (URL) -> Void
    let toggleFavorite: () -> Void
    let delete: () -> Void

    var body: some View {
        let fields = item.copyFields
        if !fields.isEmpty {
            Section {
                ForEach(fields) { field in
                    Button { perform(field) } label: { Label("Copy \(field.title.lowercased())", systemImage: field.symbol) }
                }
            }
        }
        Section {
            if item.login?.hasPassword == true {
                Button(action: reveal) { Label("Reveal password", systemImage: "eye") }
            }
            if let host = item.host, let url = URL(string: "https://\(host)") {
                Button { openSite(url) } label: { Label("Open \(host)", systemImage: "safari") }
            }
            Button(action: toggleFavorite) {
                Label(item.favorite ? "Remove from favorites" : "Add to favorites", systemImage: item.favorite ? "star.slash" : "star")
            }
        }
        Section {
            Button(role: .destructive, action: delete) { Label("Delete", systemImage: "trash") }
        }
    }
}
