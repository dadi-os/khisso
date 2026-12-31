import SwiftUI

/// FileDiffView shows what changed between two versions of a text file, by line: lines only the old side holds struck
/// on a red wash, lines only the new side holds on a sage wash, and a quiet count where unchanged lines are folded.
struct FileDiffView: View {
    let rows: [FileDiff.Row]

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in line(row) }
            }
            .padding(.vertical, Spacing.x3)
        }
        .accessibilityIdentifier("file-diff")
    }

    @ViewBuilder
    private func line(_ row: FileDiff.Row) -> some View {
        switch row {
        case .same(let text): words(" ", text).foregroundStyle(Color.inkMuted)
        case .gone(let text): words("−", text).strikethrough().foregroundStyle(Color.ink).background(Color.danger.opacity(0.14)).accessibilityLabel("Removed: \(text)")
        case .added(let text): words("+", text).foregroundStyle(Color.ink).background(Color.sage.opacity(0.24)).accessibilityLabel("Added: \(text)")
        case .gap(let count):
            Text(count == 1 ? "1 line the same" : "\(count) lines the same")
                .font(.caption).foregroundStyle(Color.inkFaint)
                .padding(.horizontal, Spacing.x4).padding(.vertical, Spacing.x2)
        }
    }

    private func words(_ mark: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.x2) {
            Text(mark).accessibilityHidden(true)
            Text(verbatim: text.isEmpty ? " " : text).frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.callout.monospaced())
        .padding(.vertical, 2)
        .padding(.horizontal, Spacing.x4)
    }
}
