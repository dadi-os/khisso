import SwiftUI

/// Talk to Dadi in the tab bar's bottom accessory, aware of where the system places it. Above the tab bar (`.expanded`) it shows
/// the dadi mark and the full line (Talk to Dadi, the draft, Dadi is routing…, dadi is offline); beside the minimised tab bar
/// (`.inline`) a smaller mark and one short word (Dadi, Draft, Routing, Offline) centred in the shorter row, never a cut
/// sentence. The system slides and resizes the glass; this view only re-lays-out, with a short smooth animation on the
/// placement change, and fills the height it is given. While the composer over the page is open its content fades out
/// (the container stays, so it never pops); a tap opens the composer. VoiceOver always hears the full line.
struct DockAccessory: View {
    let router: RouterDock
    /// True while any router run is in flight.
    let active: Bool
    /// False while dadi is out of reach.
    let online: Bool

    @Environment(\.tabViewBottomAccessoryPlacement) private var placement

    private var inline: Bool { placement == .inline }

    var body: some View {
        Button { router.compose() } label: {
            HStack(spacing: inline ? Spacing.x1 : Spacing.x2) {
                DadiMark(size: inline ? 20 : 26, active: active)
                Text(inline ? shortTitle : fullTitle)
                    .font(inline ? .subheadline.weight(.medium) : .body)
                    .foregroundStyle(online ? (router.draft.isEmpty || inline ? Color.inkMuted : .ink) : .inkFaint)
                    .lineLimit(1)
                    .truncationMode(.tail)
                if !inline { Spacer(minLength: Spacing.x2) }
            }
            .padding(.horizontal, inline ? Spacing.x2 : Spacing.x3)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: inline ? .center : .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(!online)
        .opacity(router.composing ? 0 : (online ? 1 : 0.6))
        .animation(.smooth(duration: 0.3), value: placement)
        .animation(.easeOut(duration: 0.2), value: router.composing)
        .accessibilityLabel(fullTitle)
        .accessibilityHint(online ? "Opens the message field" : "")
    }

    private var fullTitle: String {
        if !online { return "dadi is offline" }
        if active { return "Dadi is routing\u{2026}" }
        return router.draft.isEmpty ? "Talk to Dadi" : router.draft
    }

    /// One word for the inline row; routing is also carried by the mark's turning arc.
    private var shortTitle: String {
        if !online { return "Offline" }
        if active { return "Routing" }
        return router.draft.isEmpty ? "Dadi" : "Draft"
    }
}
