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
                TimelineView(.everyMinute) { context in
                    let age = RelativeAge.text(entry.time, now: context.date)
                    Text(age).font(.caption2).foregroundStyle(.inkFaint).spokenAges(age)
                }
            }
            Text(entry.title).font(.footnote).foregroundStyle(.ink).lineLimit(2).multilineTextAlignment(.leading)
            if let detail = entry.detail {
                Text(detail).font(.caption).foregroundStyle(.inkMuted).lineLimit(2).multilineTextAlignment(.leading)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
    }
    .buttonStyle(.plain)
    }
}
