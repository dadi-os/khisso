import SwiftUI

/// The foot of a thread, the scroll view's bottom bar (so the system's soft edge fades the messages under it): the room the
/// one composer needs above the thread's own bottom, and the search's match bar while the thread is searched. The status
/// pill and the scroll-to-newest button float above it as an overlay (ThreadFloat), so they never change its height.
///
/// Over the dock the composer rests in the dock's socket and the foot is empty; it keeps room only for what waits above the
/// socket (a quote, staged files, a failed send) and, while the composer is on the keyboard, for the composer. Where there
/// is no dock (landscape) the foot holds the slot the composer rests in, and says where it is.
struct ThreadFoot: View {
    /// True while the thread's search is open: its place holds the match count and the older and newer buttons.
    let searching: Bool
    /// The search's matches and the index of the current one, while the search is open.
    var search: (count: Int, index: Int?) = (0, nil)
    /// Steps the search to an older (-1) or newer (+1) match.
    var step: (Int) -> Void = { _ in }

    @Environment(ComposerStage.self) private var stage
    @Environment(\.landscape) private var wide
    @ReducedMotion private var reduced

    var body: some View {
        VStack(spacing: 0) {
            if searching {
                searchBar
                    .padding(.horizontal, Spacing.x4)
                    .padding(.vertical, Spacing.x2)
                    .transition(.opacity)
            }
            if wide {
                slot
            } else {
                Color.clear.frame(height: stage.reserve)
            }
        }
        .animation(reduced ? nil : .smooth(duration: 0.3), value: stage.reserve)
        .animation(reduced ? nil : Motion.snap, value: searching)
    }

    /// The composer's resting place where no dock is under the thread: as tall as the composer and what waits above it. It
    /// is measured only while the keyboard is down, since the keyboard lifts this bar and the composer rides the keyboard itself.
    private var slot: some View {
        Color.clear
            .frame(height: stage.rowHeight)
            .frame(maxWidth: ComposerPlacement.maxWidth)
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
                if stage.keyboardTop == nil { stage.slot = frame }
            }
            .onDisappear { stage.slot = nil }
            .padding(.horizontal, ComposerPlacement.margin)
            .padding(.top, stage.trayHeight > 0 ? stage.trayHeight + 2 * Spacing.x2 : Spacing.x2)
            .padding(.bottom, ComposerPlacement.gap)
            .frame(maxWidth: .infinity)
    }

    /// While the search is open: how many messages hold the words and which one is shown, and the older and newer buttons.
    private var searchBar: some View {
        HStack(spacing: Spacing.x3) {
            Text(search.count == 0 ? "No matches" : "\((search.index ?? 0) + 1) of \(search.count)")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.inkMuted)
                .monospacedDigit()
            Spacer(minLength: 0)
            Button { step(-1) } label: { Image(systemName: "chevron.up").frame(width: 36, height: 36) }
                .accessibilityLabel("Older match")
            Button { step(1) } label: { Image(systemName: "chevron.down").frame(width: 36, height: 36) }
                .accessibilityLabel("Newer match")
        }
        .font(.body.weight(.semibold))
        .foregroundStyle(.sageText)
        .disabled(search.count == 0)
        .padding(.leading, Spacing.x4)
        .padding(.trailing, Spacing.x1)
        .frame(minHeight: 44)
        .glassEffect(.regular.interactive(), in: .capsule)
    }
}
