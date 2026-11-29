import SwiftUI

/// Identifies a log entry for the sheet.
struct LogSheetItem: Identifiable {
    let entry: NasLogEntry
    var id: String { entry.raw }
}

/// A log entry's sheet in the shared anatomy: its message over where and when, its module and code as fact rows, and
/// the whole line, with every field it carried, in an inset card.
struct LogDetail: View {
    let entry: NasLogEntry

    var body: some View {
        ScrollView {
            DetailSheet(title: entry.title, hasRail: false) {
                SituationLine(tone: .late, text: "\(entry.service.capitalized) · \(entry.time.formatted(.relative(presentation: .numeric, unitsStyle: .wide)))")
            } facts: {
                FactRow(label: "Module", value: entry.service.capitalized)
                if let code = entry.code { FactRow(label: "Code", value: code) }
                FactRow(label: "Time", value: entry.time.formatted(.dateTime.month().day().hour().minute().second()))
            } rail: {
                EmptyView()
            } sections: {
                InsetCard(title: "Log line") {
                    Text(pretty)
                        .font(.caption.monospaced())
                        .foregroundStyle(.ink)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    /// The raw JSON line indented for reading.
    private var pretty: String {
        guard let data = entry.raw.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data),
              let out = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys]) else {
            return entry.raw
        }
        return String(decoding: out, as: UTF8.self)
    }
}
