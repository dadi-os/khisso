import SwiftUI

/// DockClearance keeps a thread's messages clear of the dock's accessory in both of its places. In a thread the tab bar
/// collapses as the reader scrolls up and expands again on the way back down, and the scroll view's own bottom inset then
/// stays at its collapsed height while SwiftUI's safe area is right again: measured on the phone, the scroll view's inset
/// was 139 pt as the thread opened, 83 pt once the dock collapsed, and still 83 pt after the accessory was back at its
/// expanded place (its top at 817 pt, SwiftUI's bottom safe area 139 pt), so the last messages rested under the accessory.
/// It compares the bottom safe area SwiftUI gives the scroll view with the inset the scroll view applies (less this margin)
/// and adds the shortfall as the scroll content's bottom margin, so the list's end and ThreadScroller's target (which reads
/// the applied inset) both clear the dock.
struct DockClearance: ViewModifier {
    /// The bottom safe area SwiftUI gives the scroll view: the dock, the foot and the keyboard.
    @State private var safe: CGFloat = 0
    /// The bottom inset the scroll view applies, this margin included.
    @State private var applied: CGFloat = 0
    /// The margin added now.
    @State private var margin: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .contentMargins(.bottom, margin, for: .scrollContent)
            .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: {
                safe = $0
                fit()
            }
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentInsets.bottom } action: {
                applied = $1
                fit()
            }
    }

    /// Sets the margin to what the applied inset, without it, falls short of the safe area.
    private func fit() {
        let wanted = max(0, safe - (applied - margin))
        if abs(wanted - margin) >= 1 { margin = wanted }
    }
}
