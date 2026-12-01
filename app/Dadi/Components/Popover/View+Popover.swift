import SwiftUI
import UIKit

extension View {
    /// Presents this as one of Khisso's popovers (the agent, a routine or reminder, a helper task): sized to its content, the
    /// grabber and the app's field held still behind it, so it never brightens the screen; no Done (the grabber, a swipe down
    /// or the VoiceOver escape closes it). The popover's content stack (marked with `popoverContent`) is measured: content that fits in nine tenths of the
    /// screen gets one detent exactly its height (no empty field under the last element); taller content gets the medium and
    /// large detents and scrolls (growing past the cap moves to large rather than back to medium). Until the first measure it opens
    /// at medium.
    func popoverPresentation() -> some View {
        modifier(FittedPopover())
    }

    /// Marks this as the content stack inside a popover's scroll view, whose height `popoverPresentation` fits the sheet to.
    func popoverContent() -> some View {
        background {
            GeometryReader { box in
                Color.clear.preference(key: PopoverContentHeight.self, value: box.size.height)
            }
        }
    }
}

/// The height of a popover's content stack, as `popoverContent` reports it.
private struct PopoverContentHeight: PreferenceKey {
    static let defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

/// Measures the popover's scroll content and fits the detents to it.
private struct FittedPopover: ViewModifier {
    /// The share of the screen's height a fitted popover may take before it becomes a scrolling medium and large sheet.
    private static let cap = 0.9

    @State private var needed: CGFloat?
    @State private var bottomInset: CGFloat = 0
    @State private var selected = PresentationDetent.medium

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { bottomInset = $0 }
            .onPreferenceChange(PopoverContentHeight.self) { content in
                MainActor.assumeIsolated { measured(content) }
            }
            .presentationDetents(detents, selection: $selected)
            .presentationDragIndicator(.visible)
            .presentationBackground { FieldBloom().environment(\.holdsStill, true) }
    }

    /// Fits the sheet to content `content` tall, with the home indicator's inset under it.
    private func measured(_ content: CGFloat) {
        guard content > 0 else { return }
        let height = (content + bottomInset).rounded(.up)
        needed = height
        if fits(height) {
            selected = .height(height)
        } else if !detents.contains(selected) {
            selected = .large
        }
    }

    private var detents: Set<PresentationDetent> {
        guard let needed, needed > 0 else { return [.medium] }
        return fits(needed) ? [.height(needed)] : [.medium, .large]
    }

    /// Whether content `height` tall fits in a fitted popover.
    private func fits(_ height: CGFloat) -> Bool {
        height > 0 && height <= Self.screenHeight * Self.cap
    }

    /// The height of the screen the app's window is on.
    private static var screenHeight: CGFloat {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.screen.bounds.height }.max() ?? 0
    }
}
