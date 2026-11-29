import SwiftUI

/// One device on dadi: its icon, name, address or setup state, and whether it is online.
struct DeviceRow: View {
    let device: NasClientDevice

    var body: some View {
    HStack(spacing: Spacing.x3) {
        Image(systemName: icon(device.nodeName))
            .font(.body.weight(.medium))
            .foregroundStyle(device.online ? Color.sageDeep : .inkFaint)
            .frame(width: 30)
        VStack(alignment: .leading, spacing: 1) {
            Text(device.nodeName).font(.subheadline.weight(.semibold)).foregroundStyle(device.online ? Color.ink : .inkFaint).lineLimit(1)
            Text(device.pending ? "Setup code not used yet" : (device.ipAddresses.first ?? ""))
                .font(.caption.monospaced())
                .foregroundStyle(device.online ? Color.inkMuted : .inkFaint)
                .lineLimit(1)
        }
        Spacer(minLength: 8)
        HStack(spacing: Spacing.x1) {
            Circle().fill(device.online ? Color.sage : .inkFaint).frame(width: 8, height: 8)
            Text(device.online ? "Online" : "Offline")
                .font(.caption)
                .foregroundStyle(device.online ? Color.sageText : .inkMuted)
        }
        .fixedSize()
    }
    .accessibilityElement(children: .combine)
    .padding(.vertical, Spacing.x2)
    .contentShape(.rect)
    }

    private func icon(_ name: String) -> String {
        let lower = name.lowercased()
        if lower == "os" { return "server.rack" }
        if lower.contains("phone") { return "iphone" }
        if lower.contains("mac") { return "laptopcomputer" }
        if lower.contains("watch") { return "applewatch" }
        return "desktopcomputer"
    }
}
