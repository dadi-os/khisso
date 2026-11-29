import SwiftUI

/// A tag's brightness as a bar on the field, filled in its mixed
/// light. Dragging sets every light at once; the bar follows the finger and
/// sends the level when let go.
struct LevelBar: View {
    let summary: GharSummary
    let commit: (Int) -> Void

    @State private var dragging: Double?

    var body: some View {
        let lit = summary.on > 0
        let level = dragging ?? Double(lit ? summary.level ?? 100 : 0)
        let fill = (summary.color ?? .white(kelvin: 2700)).color
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Rectangle().fill(Color.rule)
                Rectangle()
                    .fill(fill.opacity(0.55))
                    .frame(width: proxy.size.width * level / 100)
                Label {
                    Text(dragging != nil || lit ? "Brightness · \(Int(level))%" : "Brightness · Off")
                        .contentTransition(.numericText())
                } icon: {
                    Image(systemName: "sun.max")
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.ink)
                .padding(.leading, Spacing.x4)
            }
            .clipShape(.capsule)
            .contentShape(.capsule)
            .animation(dragging == nil ? Motion.snap : nil, value: level)
            .gesture(
                DragGesture(minimumDistance: 6)
                    .onChanged { drag in dragging = min(100, max(1, drag.location.x / proxy.size.width * 100)) }
                    .onEnded { _ in
                        if let dragging { commit(Int(dragging.rounded())) }
                        dragging = nil
                    }
            )
        }
        .frame(height: 46)
        .sensoryFeedback(.pick, trigger: Int(level / 10))
        .accessibilityElement()
        .accessibilityLabel("Brightness")
        .accessibilityValue(lit ? "\(Int(level)) percent" : "Off")
        .accessibilityAdjustableAction { direction in
            commit(Int(min(100, max(1, level + (direction == .increment ? 10 : -10)))))
        }
    }
}
