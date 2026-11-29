import SwiftUI

/// One group of identical errors from the logs: its module, code, count, time, title and detail; a tap opens it.
struct ErrorRow: View {
    let group: NasLogGroup
    /// Opens the entry's log sheet.
    let open: (NasLogEntry) -> Void

    var body: some View {
    let entry = group.entry
    return Button { open(entry) } label: {
        VStack(alignment: .leading, spacing: Spacing.x1) {
            HStack {
                Text(entry.service).font(.caption.weight(.bold)).foregroundStyle(.danger)
                if let code = entry.code {
                    Text(code).font(.caption2.monospaced()).foregroundStyle(.inkMuted)
                }
                if group.count > 1 {
                    Text("×\(group.count)").font(.caption2.weight(.semibold)).foregroundStyle(.inkMuted)
                }
                Spacer()
                Text(entry.time, style: .relative).font(.caption2).foregroundStyle(.inkFaint)
            }
            Text(entry.title).font(.footnote).foregroundStyle(.ink).lineLimit(2).multilineTextAlignment(.leading)
            if let detail = entry.detail {
                Text(detail).font(.caption).foregroundStyle(.inkMuted).lineLimit(2).multilineTextAlignment(.leading)
            }
        }
        .padding(Spacing.x3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.danger.opacity(0.06), in: .rect(cornerRadius: Radius.control, style: .continuous))
    }
    .buttonStyle(.plain)
    }
}
