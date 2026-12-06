import SwiftUI

/// LightPebble is one device on the Ghar pages: a glass pebble in the light's real colour with its brightness as the ring, its
/// name under it and one short line (60%, Off, Unreachable). An off light is bare glass; an unreachable one has a dashed ring.
/// `selected` marks the light whose inspector is docked beside the grid.
struct LightPebble: View {
    let device: GharDevice
    /// The pebble's diameter.
    var size: CGFloat = 84
    /// True while the light's inspector is docked in landscape.
    var selected = false
    /// Shows the name and short line under the glass; false draws the glass alone, as a compact tag row's small pebbles.
    var named = true

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let on = device.isLit
        let light = GharLayout.color(device)
        let strength = device.has("level") ? (device.number("brightness") ?? 100) / 100 : 1
        VStack(spacing: Spacing.x2) {
            GlassPebble(
                symbol: GharLayout.symbol(device.kind, on: on),
                hue: on ? light.color : .secondary,
                ink: on ? (scheme == .dark ? light.mixed(with: .white, by: 0.5).color : light.mixed(with: .black, by: 0.5).color) : .secondary,
                size: size,
                strength: on ? 0.3 + 0.4 * strength : 0,
                ring: ring(on: on, light: light, strength: strength)
            )
            .symbolEffect(.bounce, value: on)
            if named { caption }
        }
        .frame(maxWidth: named ? .infinity : nil)
        .opacity(device.isReachable ? 1 : 0.6)
        .contentShape(.rect)
        .dadiAnimation(Motion.settle, value: device.state)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Double-tap to switch. Hold for its controls.")
    }

    private var caption: some View {
        VStack(spacing: 2) {
            Text(device.name)
                .font(.subheadline.weight(.semibold))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, selected ? Spacing.x2 : 0)
                .padding(.vertical, selected ? 2 : 0)
                .foregroundStyle(selected ? Color.white : Color.primary)
                .glassEffect(selected ? .regular.tint(Color.sageDeep.opacity(0.9)) : .identity, in: .capsule)
            Text(GharLayout.level(device))
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .contentTransition(.numericText())
        }
    }

    private func ring(on: Bool, light: LightColor, strength: Double) -> PebbleRing {
        guard device.isReachable else { return .dashed(.secondary) }
        guard on, device.has("level") else { return .none }
        return .progress(strength, scheme == .dark ? light.color : light.mixed(with: .black, by: 0.12).color)
    }
}
