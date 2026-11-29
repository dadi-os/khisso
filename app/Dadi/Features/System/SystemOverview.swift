import SwiftUI

/// The box at a glance, as the first rows of System: whether dadi is healthy and how long it has been up, then the CPU,
/// memory and disk as system capacity gauges that turn amber past 65 percent and red past 85.
struct SystemOverview: View {
    let status: NasStatus
    /// True while every module's health check passes.
    let healthy: Bool

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(healthy ? "dadi is healthy" : "Something's down").font(.headline)
                Text("Up \(SystemPage.uptime(status.uptimeSeconds))").font(.subheadline).foregroundStyle(.secondary)
            }
        } icon: {
            Image(systemName: healthy ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(healthy ? Color.sageDeep : .danger)
                .symbolEffect(.bounce, value: healthy)
        }
        HStack {
            gauge("CPU", status.cpu.usedPercent)
            gauge("Memory", status.memory.usedPercent)
            gauge("Disk", status.disk.usedPercent)
        }
        .padding(.vertical, Spacing.x2)
    }

    private func gauge(_ title: String, _ percent: Double) -> some View {
        VStack(spacing: Spacing.x2) {
            Gauge(value: min(max(percent, 0), 100), in: 0...100) {
                Text(title)
            } currentValueLabel: {
                Text("\(Int(percent.rounded()))").monospacedDigit()
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .tint(percent > 85 ? Color.danger : percent > 65 ? .clay : .sageDeep)
            .animation(Motion.settle, value: percent)
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title) \(Int(percent)) percent used")
    }
}
