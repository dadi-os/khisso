import SwiftUI

extension View {
    /// A page of Home on the field under its floating top bar, running the full height of the screen; the native tab bar and its
    /// accessory float over the foot in both orientations.
    func homeChrome(bar: HomeTopBar) -> some View {
        frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { FieldBloom() }
            .scrollEdgeEffectStyle(.soft, for: .all)
            .safeAreaBar(edge: .top) { bar }
    }
}

/// Puts the keyboard away, whichever field has it.
@MainActor
func dismissKeyboard() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}
