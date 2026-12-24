import SwiftUI

/// NameStatus is an agent's name with its status in a slot before it, the one place an agent's busy state is drawn. Idle, there
/// is no slot and the name sits flush left. When the agent starts working the name slides right (180 ms) and Thaali's flowing
/// dots take the slot; waiting always follows working, so the same dots come to rest there. Under Reduce Motion the slot opens at
/// once and the dots hold still, working as a pass in flight and waiting parked evenly on the line. The slot is hidden from
/// VoiceOver: the row's own label says the state.
struct NameStatus<Name: View>: View {
    let state: AgentState
    /// The name's font, which sets the slot's height so the dots sit on the name's first line however large the type.
    var font: Font = .subheadline.weight(.semibold)
    /// How large the dots are drawn against ProcessingMark's own size, before Dynamic Type.
    var markScale: CGFloat = 0.8
    @ViewBuilder let name: () -> Name

    @ReducedMotion private var reduceMotion
    @ScaledMetric(relativeTo: .subheadline) private var unit: CGFloat = 1

    private var busy: Bool { state == .working || state == .waiting }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            if busy { slot.transition(.drift(edge: .leading)) }
            name()
        }
        .dadiAnimation(reduceMotion ? nil : Motion.fast, value: busy)
    }

    private var slot: some View {
        let scale = markScale * unit
        return Text(" ")
            .font(font)
            .frame(width: ProcessingMark.size.width * scale + Spacing.x2)
            .overlay(alignment: .leading) { ProcessingMark(scale: scale, parked: state == .waiting) }
            .accessibilityHidden(true)
    }
}
