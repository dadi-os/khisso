import SwiftUI

/// One device as a tile, the only card on the Ghar pages. A lit light's tile
/// takes its color, as strong as it is bright, with the icon disc in the full
/// color; an off tile is quiet bone with a hairline.
struct LightTile: View {
    let device: GharDevice
    var height: CGFloat = 124

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let on = device.isOn == true && device.online
        let light = GharLayout.color(device)
        let strength = device.has("level") ? (device.number("brightness") ?? 100) / 100 : 1
        let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            Image(systemName: GharLayout.symbol(device.kind, on: on))
                .font(.body.weight(.semibold))
                .foregroundStyle(on ? light.mixed(with: .black, by: 0.65).color : Color.inkFaint)
                .symbolEffect(.bounce, value: on)
                .frame(width: 40, height: 40)
                .background(on ? light.color : Color.boneDeep, in: .circle)
            Spacer(minLength: 6)
            VStack(alignment: .leading, spacing: 2) {
                Text(device.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.ink)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Text(GharLayout.status(device))
                    .font(.footnote)
                    .foregroundStyle(on ? GharInk.soft(light, scheme) : Color.inkMuted)
                    .lineLimit(1)
                    .contentTransition(.numericText())
            }
        }
        .padding(Spacing.x3)
        .frame(maxWidth: .infinity, minHeight: height, maxHeight: .infinity, alignment: .leading)
        .background(on ? light.color.opacity(0.14 + 0.22 * strength) : Color.bone, in: shape)
        .overlay(shape.strokeBorder(on ? light.color.opacity(0.55 + 0.4 * strength) : Color.rule, lineWidth: 1))
        .opacity(device.online ? 1 : 0.55)
        .animation(.spring(response: 0.45, dampingFraction: 0.85), value: device.state)
        .contentShape(shape)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Double-tap to switch. Hold for its controls.")
    }
}
