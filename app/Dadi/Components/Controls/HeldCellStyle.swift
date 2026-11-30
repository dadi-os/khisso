import SwiftUI

/// HeldCellStyle is the press of a Now tile or an Agents row: the moment a finger lands, a soft card fades in behind the cell
/// (icon, name and line) so it reads as one object about to be picked up; it fades out on release or when a scroll takes the
/// touch. Holding on hands the same cell, on an opaque card (`liftedCard()`), to the system context menu, which lifts it in
/// place with its shadow and dims the page. Nothing scales here: the lift is the system's.
struct HeldCellStyle: ButtonStyle {
    @ReducedMotion private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(Color.primary.opacity(configuration.isPressed ? 0.07 : 0), in: .rect(cornerRadius: Radius.card, style: .continuous))
            .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

extension View {
    /// The cell as the context menu lifts it: on an opaque rounded card at the card radius, so the system's lift reads as the
    /// cell pulled off the page rather than its icon and text floating.
    func liftedCard() -> some View {
        background(Color(.systemBackground), in: .rect(cornerRadius: Radius.card, style: .continuous))
    }
}
