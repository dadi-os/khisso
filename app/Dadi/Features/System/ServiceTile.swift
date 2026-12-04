import SwiftUI

/// One module's health as a tile of System's services grid, as the page drew it before it became a grouped list: a dot in
/// its colour (sage, or the danger colour while it is down), its name and Healthy or Down, on the near-white card.
struct ServiceTile: View {
    let service: NasStatus.Service

    /// The tile's corner radius, which the HoldCell around it takes so the lifted shape is the tile.
    static let corner = Radius.control

    var body: some View {
        HStack(spacing: Spacing.x2) {
            Circle()
                .fill(service.healthy ? Color.sage : .danger)
                .frame(width: 8, height: 8)
            Text(service.name.capitalized).font(.subheadline.weight(.semibold)).foregroundStyle(.ink).lineLimit(1)
            Spacer(minLength: Spacing.x1)
            Text(service.healthy ? "Healthy" : "Down")
                .font(.caption)
                .foregroundStyle(service.healthy ? Color.inkMuted : .danger)
        }
        .padding(.horizontal, Spacing.x4)
        .frame(minHeight: 48)
        .background(.thinMaterial, in: .rect(cornerRadius: Self.corner, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: Self.corner, style: .continuous).strokeBorder(Color.rule, lineWidth: 0.5) }
        .contentShape(.rect(cornerRadius: Self.corner, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}
