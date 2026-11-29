import SwiftUI

/// A capsule chip: bone text when chosen (the caller lays the sage fill
/// under it, so the fill can slide between chips), outlined otherwise, dashed
/// for one that makes something new.
struct Chip: View {
    let title: String
    var symbol: String?
    var selected = false
    var dashed = false
    var height: CGFloat = 34

    var body: some View {
        let shape = Capsule()
        HStack(spacing: Spacing.x1) {
            if let symbol {
                Image(systemName: symbol).font(.caption2.weight(.semibold))
            }
            Text(title)
                .font(.footnote.weight(selected || dashed ? .semibold : .medium))
                .lineLimit(1)
        }
        .fixedSize()
        .foregroundStyle(selected ? Color.bone : .sageDeep)
        .padding(.horizontal, Spacing.x3)
        .frame(height: height)
        .overlay {
            if dashed {
                shape.strokeBorder(Color.sageLine, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
            } else if !selected {
                shape.strokeBorder(Color.sageLine.opacity(0.7), lineWidth: 1)
            }
        }
        .contentShape(shape)
    }
}
