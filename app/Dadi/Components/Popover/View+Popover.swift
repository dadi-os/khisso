import SwiftUI

extension View {
    /// Presents this as one of Khisso's popovers (the agent, a routine or reminder, a helper task): the medium and
    /// large detents, the grabber and the app's field held still behind it, so it never brightens the screen; no Done (the
    /// grabber, a swipe down or the VoiceOver escape closes it).
    func popoverPresentation() -> some View {
        presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
            .presentationBackground { FieldBloom().environment(\.holdsStill, true) }
    }
}
