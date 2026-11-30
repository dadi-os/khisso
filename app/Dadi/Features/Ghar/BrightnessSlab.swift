import SwiftUI

/// BrightnessSlab is a tag's or a light's brightness as a glass slab that fills from the bottom in the
/// light's colour, with the level large and one power button. Custom because Apple's vertical brightness slab lives only in Control Center. Dragging up or down sets every light; it follows the
/// finger and sends the level when let go.
struct BrightnessSlab: View {
    let devices: [GharDevice]
    /// The slab's height.
    var height: CGFloat = 176
    /// Draws the status text and the power button; a sheet that has its own switch leaves them out.
    var showsStatus = true
    let switchTag: (Bool) -> Void
    let commit: (Int) -> Void

    @Environment(\.colorScheme) private var scheme
    @State private var dragging: Double?
    /// How much the text size has grown the slab, so its words keep their room.
    @ScaledMetric(relativeTo: .largeTitle) private var growth: CGFloat = 1

    var body: some View {
        let summary = GharLayout.summary(devices)
        let lit = summary.on > 0 || dragging != nil
        let light = summary.color ?? .white(kelvin: 2700)
        let level = dragging ?? Double(summary.on > 0 ? summary.level ?? 100 : 0)
        let tinted = lit && scheme == .light
        let shape = RoundedRectangle(cornerRadius: 34, style: .continuous)
        GeometryReader { proxy in
            ZStack(alignment: .bottom) {
                Rectangle()
                    .fill(scheme == .dark ? light.color.opacity(0.6) : light.mixed(with: .white, by: 0.35).color)
                    .frame(height: proxy.size.height * level / 100)
                VStack(alignment: .leading) {
                    if showsStatus {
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
                                Button { switchTag(summary.on == 0) } label: { Image(systemName: "power").frame(width: Spacing.x6, height: Spacing.x6) }
                                    .buttonStyle(.glass)
                                    .buttonBorderShape(.circle)
                                    .accessibilityLabel(summary.on > 0 ? "Switch off" : "Switch on")
                            }
                        }
                    }
                    Spacer()
                    HStack(alignment: .firstTextBaseline, spacing: Spacing.x1) {
                        Text(lit ? "\(Int(level))%" : "Off")
                            .font(.largeTitle.weight(.bold))
                            .tracking(-1.5)
                            .foregroundStyle(tinted ? GharInk.deep(light) : Color.ink)
                            .contentTransition(.numericText())
                    }
                }
                .padding(Spacing.x5)
            }
            .clipShape(shape)
            .background { Color.clear.glassEffect(.regular, in: shape) }
            .contentShape(shape)
            .dadiAnimation(dragging == nil ? Motion.settle : nil, value: level)
            .gesture(
                DragGesture(minimumDistance: 6)
                    .onChanged { drag in dragging = min(100, max(1, (1 - drag.location.y / proxy.size.height) * 100)) }
                    .onEnded { _ in
                        if let dragging { commit(Int(dragging.rounded())) }
                        dragging = nil
                    }
            )
        }
        .frame(height: height * growth)
        .sensoryFeedback(.pick, trigger: Int(level / 10))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Tag brightness")
        .accessibilityValue(summary.on > 0 ? "\(Int(level)) percent" : "Off")
        .accessibilityAdjustableAction { direction in
            commit(Int(min(100, max(1, level + (direction == .increment ? 10 : -10)))))
        }
    }
}
