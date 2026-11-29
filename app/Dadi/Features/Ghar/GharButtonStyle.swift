import SwiftUI

/// A rounded action on the field: bone with a sage hairline, or filled sage
/// for the main one.
struct GharButtonStyle: ButtonStyle {
    var prominent = false
    var height: CGFloat = 40

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(prominent ? Color.bone : .ink)
            .padding(.horizontal, Spacing.x4)
            .frame(height: height)
            .background(prominent ? Color.sageDeep : .bone, in: .capsule)
            .overlay {
                if !prominent { Capsule().strokeBorder(Color.sageLine, lineWidth: 1) }
            }
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(Motion.snap, value: configuration.isPressed)
    }
}
