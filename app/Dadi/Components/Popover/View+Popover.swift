import SwiftUI
import UIKit

extension View {
    /// Presents this as one of Khisso's popovers (the agent, a reminder, a helper task): sized to its content, the
    /// grabber and the app's field held still behind it, so it never brightens the screen; no Done (the grabber, a swipe down
    /// or the VoiceOver escape closes it). The popover's content stack (marked with `popoverContent`) is measured: content that fits in nine tenths of the
    /// screen gets a sheet exactly its height, so the stack's own 24 pt above and below are the only whitespace (the sheet adds
    /// the bottom safe area to a detent's height, so the detent is the content less that inset, and the content runs over the
    /// inset rather than stopping above it, which had left about 64 pt of empty field under the last card); taller content gets the medium and
    /// large detents and scrolls (growing past the cap moves to large rather than back to medium). Until the first measure it opens
    /// at medium.
    func popoverPresentation() -> some View {
        modifier(FittedPopover())
    }

    /// Presents this as a full-page popover in the same language (the Planner's Checklist, Someday): the whole height, the
    /// grabber and the app's field held still behind it, and no Done; a swipe down closes it.
    func pagePopoverPresentation() -> some View {
        presentationDetents([.large])
            .presentationDragIndicator(.visible)
            .presentationBackground { FieldBloom().environment(\.holdsStill, true) }
    }

    /// Presents this as a half-page popover in the same language (the Planner's Tasks): it opens at half the height and pulls
    /// up to the whole of it, with the grabber and the app's field held still behind it, and no Done; a swipe down closes it.
    func halfPopoverPresentation() -> some View {
        presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
            .presentationBackground { FieldBloom().environment(\.holdsStill, true) }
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
    @State private var selected = PresentationDetent.medium

    func body(content: Content) -> some View {
        content
            .ignoresSafeArea(.container, edges: .bottom)
            .onPreferenceChange(PopoverContentHeight.self) { content in
                MainActor.assumeIsolated { measured(content) }
            }
            .presentationDetents(detents, selection: $selected)
            .presentationDragIndicator(.visible)
            .presentationBackground { FieldBloom().environment(\.holdsStill, true) }
    }

    /// Fits the sheet to content `content` tall: the detent is the content less the bottom inset the sheet adds to it.
    private func measured(_ content: CGFloat) {
        guard content > 0 else { return }
        let height = (content - Self.bottomInset).rounded(.up)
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

    /// The bottom safe area of the app's window (the home indicator's), which a sheet adds under its detent.
    private static var bottomInset: CGFloat {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow?.safeAreaInsets.bottom }.max() ?? 0
    }

    /// The height of the screen the app's window is on.
    private static var screenHeight: CGFloat {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.screen.bounds.height }.max() ?? 0
    }
}
