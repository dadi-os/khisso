import SwiftUI

/// The box at a glance, as System opened before it became a grouped list: whether dadi is healthy and how long it has been
/// up, over the processor, memory and disk as three rings (sage, amber past 65 percent, red past 85), on one near-white card.
struct SystemOverview: View {
    let status: NasStatus
    /// True while every module's health check passes.
    let healthy: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.x4) {
            HStack(spacing: Spacing.x3) {
                Image(systemName: healthy ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                    .font(.title2)
                    .foregroundStyle(healthy ? Color.sageDeep : .danger)
                    .symbolEffect(.bounce, value: healthy)
                VStack(alignment: .leading, spacing: 2) {
                    Text(healthy ? "dadi is healthy" : "Something's down").font(.title3.weight(.semibold)).foregroundStyle(.ink)
                    Text("Up \(SystemPage.uptime(status.uptimeSeconds))").font(.subheadline).foregroundStyle(.inkMuted)
                }
            }
            .accessibilityElement(children: .combine)
            HStack(spacing: 0) {
                SystemRing(title: "CPU", percent: status.cpu.usedPercent)
                SystemRing(title: "Memory", percent: status.memory.usedPercent)
                SystemRing(title: "Disk", percent: status.disk.usedPercent)
            }
        }
        .padding(Spacing.x5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.thinMaterial, in: .rect(cornerRadius: Radius.panel, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: Radius.panel, style: .continuous).strokeBorder(Color.rule, lineWidth: 0.5) }
    }
}
