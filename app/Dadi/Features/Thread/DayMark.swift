import SwiftUI

/// A day's heading in a thread: Today, Yesterday, or the date, set quietly so the messages lead.
struct DayMark: View {
    let date: Date

    var body: some View {
        Text(label)
            .font(.caption2.weight(.medium))
            .foregroundStyle(.inkFaint)
            .frame(maxWidth: .infinity)
            .padding(.top, Spacing.x2)
    }

    private var label: String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return "Today" }
        if calendar.isDateInYesterday(date) { return "Yesterday" }
        return date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day())
    }
}
