import SwiftUI

/// ListedSection is a page section over a list of things: the shared SectionHeader (with its count or summary and an optional
/// trailing control) over the rows, and nothing at all while the list is empty, so no page draws a section that says None or
/// 0. A page with nothing at all shows its own calm empty state instead, and loading and failure keep their own views.
struct ListedSection<Item: Identifiable, Trailing: View, Rows: View>: View {
    let title: String
    let items: [Item]
    /// The phrase beside the title ("3", "2 online"); nil for none.
    var summary: String?
    @ViewBuilder let trailing: () -> Trailing
    @ViewBuilder let rows: ([Item]) -> Rows

    var body: some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                SectionHeader(title: title, count: summary, trailing: trailing)
                rows(items)
            }
        }
    }
}

extension ListedSection where Trailing == EmptyView {
    /// A section with no trailing control.
    init(title: String, items: [Item], summary: String? = nil, @ViewBuilder rows: @escaping ([Item]) -> Rows) {
        self.init(title: title, items: items, summary: summary, trailing: { EmptyView() }, rows: rows)
    }
}
