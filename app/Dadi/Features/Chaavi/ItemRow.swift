import LocalAuthentication
import SwiftUI
import UIKit

/// One vault item as a list row, as Passwords lists them: its site's icon (a star when it is a favorite), name and
/// username, and a copy button for logins with a password.
struct ItemRow: View {
    let item: ChaaviItem
    let icons: SiteIcons
    let copy: () -> Void

    var body: some View {
        HStack(spacing: Spacing.x3) {
            SiteTile(item: item, icons: icons)
                .overlay(alignment: .topTrailing) {
                    if item.favorite {
                        Image(systemName: "star.fill").font(.caption2).foregroundStyle(.clay).offset(x: 4, y: -4)
                    }
                }
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name).foregroundStyle(Color.primary).lineLimit(1)
                Text(item.login?.username ?? ChaaviItem.kindName(item.type))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            if item.login?.hasPassword == true {
                Button(action: copy) {
                    Image(systemName: "doc.on.doc")
                        .frame(minWidth: 44, minHeight: 44)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Copy password for \(item.name)")
            }
        }
        .contentShape(.rect)
    }
}
