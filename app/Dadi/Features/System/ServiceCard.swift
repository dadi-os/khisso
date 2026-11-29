import SwiftUI

/// One module's health as a row: a dot, its name and Healthy or Down.
struct ServiceCard: View {
    let service: NasStatus.Service

    var body: some View {
    HStack(spacing: Spacing.x2) {
        Circle()
            .fill(service.healthy ? Color.sage : .danger)
            .frame(width: 9, height: 9)
            .shadow(color: (service.healthy ? Color.sage : .danger).opacity(0.6), radius: 4)
        Text(service.name.capitalized).font(.subheadline.weight(.semibold)).foregroundStyle(.ink)
        Spacer()
        Text(service.healthy ? "Healthy" : "Down")
            .font(.caption)
            .foregroundStyle(service.healthy ? Color.inkMuted : .danger)
    }
    .padding(Spacing.x3)
    .background(.boneRaised.opacity(0.7), in: .rect(cornerRadius: Radius.card, style: .continuous))
    .contentShape(.rect(cornerRadius: Radius.card))
    }
}
