import SwiftUI

/// One drive: its model, how much is free, a bar of what is used (red over 85 percent) and where it is mounted.
struct DriveRow: View {
    let disk: NasStatus.Disk

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.x2) {
            HStack {
                Text(disk.model ?? disk.name).font(.subheadline.weight(.semibold)).foregroundStyle(.ink).lineLimit(1)
                Spacer()
                Text("\(ByteCountFormatter.string(fromByteCount: disk.freeBytes, countStyle: .file)) free")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.inkMuted)
            }
            ProgressView(value: disk.usedPercent, total: 100).tint(disk.usedPercent > 85 ? .danger : .sage)
            Text(disk.mount).font(.caption2.monospaced()).foregroundStyle(.inkFaint)
        }
    }
}
