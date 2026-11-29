import SwiftUI

/// The tag's brightness as a tall slab that fills from the bottom in the
/// lights' mixed light. Dragging up or down sets every light; it follows the
/// finger and sends the level when let go.
struct TagSlab: View {
    let devices: [GharDevice]
    let switchTag: (Bool) -> Void
    let commit: (Int) -> Void

    @Environment(\.colorScheme) private var scheme
    @State private var dragging: Double?

    var body: some View {
        let summary = GharLayout.summary(devices)
        let lit = summary.on > 0 || dragging != nil
        let light = summary.color ?? .white(kelvin: 2700)
        let level = dragging ?? Double(summary.on > 0 ? summary.level ?? 100 : 0)
        let tinted = lit && scheme == .light
        let shape = RoundedRectangle(cornerRadius: 34, style: .continuous)
        GeometryReader { proxy in
            ZStack(alignment: .bottom) {
                Rectangle().fill(Color.rule)
                Rectangle()
                    .fill(scheme == .dark ? light.color.opacity(0.6) : light.mixed(with: .white, by: 0.35).color)
                    .frame(height: proxy.size.height * level / 100)
                VStack(alignment: .leading) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(GharLayout.status(summary))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(tinted ? light.mixed(with: .black, by: 0.65).color : Color.ink)
                                .contentTransition(.numericText())
                            if let colors = GharLayout.colorNames(devices) {
                                Text(colors)
                                    .font(.footnote)
                                    .foregroundStyle(tinted ? light.mixed(with: .black, by: 0.52).color : Color.inkMuted)
                            }
                        }
                        Spacer()
                        if summary.total > 0 {
                            Toggle("Switch the whole tag", isOn: Binding { summary.on > 0 } set: { switchTag($0) }).labelsHidden()
                        }
                    }
                    Spacer()
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.x1) {
                        Text(lit ? "\(Int(level))%" : "Off")
                            .font(.largeTitle.weight(.bold))
                            .tracking(-1.5)
                            .foregroundStyle(tinted ? GharInk.deep(light) : Color.ink)
                            .contentTransition(.numericText())
                        if lit {
                            Text("brightness")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(tinted ? light.mixed(with: .black, by: 0.6).color : Color.inkMuted)
                        }
                    }
                }
                .padding(Spacing.x5)
            }
            .clipShape(shape)
            .contentShape(shape)
            .animation(dragging == nil ? Motion.settle : nil, value: level)
            .gesture(
                DragGesture(minimumDistance: 6)
                    .onChanged { drag in dragging = min(100, max(1, (1 - drag.location.y / proxy.size.height) * 100)) }
                    .onEnded { _ in
                        if let dragging { commit(Int(dragging.rounded())) }
                        dragging = nil
                    }
            )
        }
        .frame(height: 176)
        .sensoryFeedback(.pick, trigger: Int(level / 10))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Tag brightness")
        .accessibilityValue(summary.on > 0 ? "\(Int(level)) percent" : "Off")
        .accessibilityAdjustableAction { direction in
            commit(Int(min(100, max(1, level + (direction == .increment ? 10 : -10)))))
        }
    }
}
