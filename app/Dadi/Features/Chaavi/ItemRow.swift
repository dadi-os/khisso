import LocalAuthentication
import SwiftUI
import UIKit

/// One vault item in the list: its site's initial, name, username, and a copy
/// button for logins with a password.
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
                Text(item.name).font(.body.weight(.semibold)).foregroundStyle(.ink).lineLimit(1)
                Text(item.login?.username ?? ChaaviItem.kindName(item.type))
                    .font(.footnote)
                    .foregroundStyle(.inkMuted)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            if item.login?.hasPassword == true {
                Button(action: copy) {
                    Image(systemName: "doc.on.doc")
                        .font(.subheadline.weight(.medium))
                        .frame(width: 22, height: 22)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .accessibilityLabel("Copy password for \(item.name)")
            }
        }
        .padding(Spacing.x3)
        .background(.boneRaised.opacity(0.7), in: .rect(cornerRadius: 18, style: .continuous))
        .contentShape(.rect)
    }
}
