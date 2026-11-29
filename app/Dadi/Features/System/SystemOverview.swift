import SwiftUI

/// The box at a glance: whether dadi is healthy, how long it has been up, and the CPU, memory and disk rings.
struct SystemOverview: View {
    let status: NasStatus
    /// True while every module's health check passes.
    let healthy: Bool

    var body: some View {
    VStack(spacing: Spacing.x4) {
        HStack(spacing: Spacing.x2) {
                            Image(systemName: healthy ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                .font(.title2)
                .foregroundStyle(healthy ? Color.sageDeep : .danger)
                .symbolEffect(.bounce, value: healthy)
            VStack(alignment: .leading, spacing: 1) {
                Text(healthy ? "dadi is healthy" : "Something's down")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.ink)
                Text("Up \(SystemPage.uptime(status.uptimeSeconds))")
                    .font(.footnote)
                    .foregroundStyle(.inkMuted)
            }
            Spacer()
        }
        HStack(spacing: 0) {
            SystemRing(title: "CPU", percent: status.cpu.usedPercent)
            SystemRing(title: "Memory", percent: status.memory.usedPercent)
            SystemRing(title: "Disk", percent: status.disk.usedPercent)
        }
    }
    .padding(Spacing.x5)
    .glassEffect(.regular, in: .rect(cornerRadius: 28))
    }
}
