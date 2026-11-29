import SwiftUI

/// The lifted item, its menu and the lightly dimmed screen under them, drawn by `.liftMenuHost()` in full-screen coordinates
/// (the same ones the held item was measured in).
struct LiftOverlay: View {
    let stage: LiftStage

    @ReducedMotion private var reduced
    @State private var menuSize: CGSize = .zero

    var body: some View {
        GeometryReader { proxy in
            let insets = proxy.safeAreaInsets
            let bounds = CGSize(width: proxy.size.width + insets.leading + insets.trailing, height: proxy.size.height + insets.top + insets.bottom)
            ZStack(alignment: .topLeading) {
                if let lift = stage.lift {
                    backdrop
                    lifted(lift)
                    menu(lift, at: LiftStage.menuOrigin(item: lift.frame, menu: menuSize, bounds: bounds, insets: insets))
                }
            }
            .frame(width: bounds.width, height: bounds.height, alignment: .topLeading)
            .ignoresSafeArea()
        }
    }

    /// The screen behind the lift, dimmed and blurred a little; a tap or a drag on it settles the lift.
    private var backdrop: some View {
        ZStack {
            Rectangle().fill(.ultraThinMaterial).opacity(0.55)
            Color.black.opacity(0.1)
        }
        .opacity(stage.raised ? 1 : 0)
        .contentShape(.rect)
        .allowsHitTesting(stage.raised)
        .onTapGesture { stage.drop() }
        .gesture(DragGesture(minimumDistance: 12).onChanged { _ in stage.drop() })
        .accessibilityLabel("Close menu")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { stage.drop() }
    }

    /// A copy of the held item where it sits, raised on a soft shadow inside a hairline that follows its corners.
    private func lifted(_ lift: LiftStage.Lift) -> some View {
        let shape = RoundedRectangle(cornerRadius: lift.corner + lift.inset, style: .continuous)
        return lift.content
            .frame(width: lift.frame.width, height: lift.frame.height)
            .padding(lift.inset)
            .background { if lift.inset > 0 { shape.fill(Color.boneRaised) } }
            .overlay { shape.strokeBorder(Color.sageLine.opacity(stage.raised ? 1 : 0), lineWidth: 1) }
            .scaleEffect(stage.raised && !reduced ? LiftStage.scale : 1)
            .shadow(color: .black.opacity(stage.raised ? 0.16 : 0), radius: 18, y: 8)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .position(x: lift.frame.midX, y: lift.frame.midY)
    }

    /// The actions as rows on a raised panel, hanging from the lifted item; choosing one settles the lift.
    private func menu(_ lift: LiftStage.Lift, at origin: CGPoint) -> some View {
        let below = origin.y >= lift.frame.maxY
        return VStack(spacing: 0) {
            Group(subviews: lift.actions) { rows in
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                    if index > 0 { Hairline() }
                    row
                }
            }
        }
        .buttonStyle(LiftRow())
        .labelStyle(LiftRowLabel())
        .frame(width: 250)
        .background(.regularMaterial, in: .rect(cornerRadius: Radius.card, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(Color.rule, lineWidth: 1) }
        .clipShape(.rect(cornerRadius: Radius.card, style: .continuous))
        .shadow(color: .black.opacity(0.12), radius: 16, y: 6)
        .simultaneousGesture(TapGesture().onEnded { stage.drop() })
        .allowsHitTesting(stage.raised)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { menuSize = $0 }
        .scaleEffect(stage.raised || reduced ? 1 : 0.94, anchor: below ? .top : .bottom)
        .opacity(stage.raised && menuSize != .zero ? 1 : 0)
        .offset(x: origin.x, y: origin.y)
    }
}

/// A menu row: the title leading, the symbol trailing, as the system's menus set them.
private struct LiftRowLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: Spacing.x3) {
            configuration.title
            Spacer(minLength: Spacing.x2)
            configuration.icon.frame(width: 22)
        }
    }
}

/// A menu row's press and role: ink, or danger red for a destructive action, on a faint wash while pressed.
private struct LiftRow: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body)
            .foregroundStyle(configuration.role == .destructive ? Color.danger : Color.ink)
            .padding(.horizontal, Spacing.x4)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .background(configuration.isPressed ? Color.ink.opacity(0.08) : .clear)
            .contentShape(.rect)
    }
}
