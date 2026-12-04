import SwiftUI

/// Composer is the one message composer: a single view, mounted once over the pages, that Talk to Dadi and every thread
/// write through. It rests in the dock's socket as the dock's own words; the keyboard picks it up as its top reaches it and
/// sets it back down on the way out, and between the two it is placed frame by frame from where the keyboard and the socket
/// are drawn (ComposerPlacement over ComposerStage), so a finger dragging the keyboard down carries it, and letting go either
/// way finishes the same motion; a tap on the page above it, or a drag down there, sets it down (ComposerTracker), the plus going in first. Its shapes (ComposerRow) flow out of the field as it lifts and back in as it lands. What
/// waits to go with the message (the owner's `tray`, a refused file, the staged files) sits above it in either place.
///
/// Where there is no dock (landscape) it rests open in the slot a thread keeps at its foot, or below the screen for Talk to
/// Dadi, and rides the keyboard the same way.
struct Composer<Tray: View>: View {
    let stage: ComposerStage
    /// Whose words these are: Talk to Dadi's or one agent's. The same composer serves each in turn.
    let subject: String
    @Binding var text: String
    /// Photos and files waiting to go with the message.
    @Binding var files: [DraftFile]
    /// What the empty field says; `brief` where the dock is too narrow for it (the tab bar minimised).
    let placeholder: String
    let brief: String
    /// The dadi mark leads the words.
    let mark: Bool
    /// The mark's arc turns: Dadi is routing.
    let working: Bool
    /// A send is in flight: the button spins and another send waits.
    let busy: Bool
    /// False while dadi is out of reach: the composer dims and cannot be opened.
    let enabled: Bool
    /// The page dims under the lifted composer and a touch on it sets the composer down (Talk to Dadi, which is not the
    /// page's own).
    let dims: Bool
    /// True while the cursor is wanted in the field; the composer turns it off when the field loses the keyboard.
    @Binding var focusing: Bool
    /// What the owner shows above the row: a quote, a failed send.
    @ViewBuilder let tray: Tray
    /// Sends the message.
    let send: () -> Void

    @FocusState private var focused: Bool
    @ReducedMotion private var reduced
    /// True from taking the keyboard until the row is back at rest: while it is, the row follows the keyboard.
    @State private var riding = false
    /// True once the row is far enough out of the dock to stand open, with a little slack either way so it never flickers.
    @State private var open = false
    /// Why the last photo or file was not added.
    @State private var problem: String?

    /// The plus is out only while the composer stands expanded: the keyboard all the way up and still, the field holding it,
    /// and nothing setting it down. A finger taking the keyboard, or a touch that sets the composer down, puts it in first.
    private var expanded: Bool { open && focused && stage.keyboardOut && !stage.leaving }
    /// How long the plus is given to go in before the keyboard is let go.
    private static var retreat: Duration { .milliseconds(170) }

    /// Whether `text` or `files` give a message to send while nothing is `sending`.
    nonisolated static func canSend(text: String, files: Int, sending: Bool) -> Bool {
        !sending && (files > 0 || !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    var body: some View {
        GeometryReader { proxy in
            let screen = CGRect(origin: .zero, size: proxy.size)
            let place = ComposerPlacement.place(rest: stage.rest, keyboardTop: riding ? stage.keyboardTop : nil, screen: screen)
            ZStack(alignment: .bottomLeading) {
                if dims { scrim(place.morph * place.presence, height: screen.height) }
                VStack(alignment: .leading, spacing: 0) {
                    waiting
                        .frame(width: place.openWidth)
                        .offset(x: place.openX)
                    row(place)
                        .frame(width: place.width)
                        .offset(x: place.x)
                }
                .offset(y: place.bottom - screen.maxY)
                .opacity(place.presence)
                .allowsHitTesting(place.presence > 0)
                .accessibilityHidden(place.presence == 0)
            }
            .frame(width: screen.width, height: screen.height, alignment: .bottomLeading)
            .onChange(of: place.morph > (open ? 0.35 : 0.65), initial: true) { _, now in open = now }
            .background { ComposerTracker(stage: stage, padding: stage.dismissPadding).allowsHitTesting(false) }
        }
        .ignoresSafeArea()
        .onChange(of: focusing, initial: true) { _, now in focused = now }
        .onChange(of: focused) { _, has in
            if focusing != has { focusing = has }
            stage.leaving = false
            if has {
                if stage.keyboardTop == nil { riding = true } else { withAnimation(reduced ? nil : Motion.snap) { riding = true } }
            } else if stage.keyboardUp {
                // Another field took the keyboard: nothing is going to carry the row down, so it goes back by itself.
                withAnimation(reduced ? nil : Motion.snap) { riding = false }
            }
        }
        .task(id: stage.leaving) {
            guard stage.leaving else { return }
            if open, stage.keyboardOut, !reduced {
                do { try await Task.sleep(for: Self.retreat) } catch { return }
            }
            focused = false
            stage.leaving = false
        }
        .onChange(of: stage.keyboardTop == nil) { _, down in if down, !focused { riding = false } }
        .onChange(of: riding && stage.keyboardUp, initial: true) { _, now in stage.lifted = now }
        .onDisappear { stage.lifted = false }
    }

    private func row(_ place: ComposerPlacement) -> some View {
        ComposerRow(text: $text, files: $files, prompt: prompt(place), label: placeholder.trimmingCharacters(in: CharacterSet(charactersIn: "\u{2026}")), subject: subject,
                    mark: mark, working: working, busy: busy, enabled: enabled, open: open, expanded: expanded, morph: place.morph, minHeight: place.minHeight, focused: $focused, problem: $problem, send: send)
            .dynamicTypeSize(...(open ? DynamicTypeSize.accessibility5 : .accessibility2))
            .simultaneousGesture(DragGesture(minimumDistance: 16).onEnded { drag in
                // A swipe down on the composer itself sets it down: the keyboard goes on its own curve and carries the row.
                if focused, drag.translation.height > 24, drag.translation.height > abs(drag.translation.width) { stage.leaving = true }
            })
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { stage.rowHeight = $0 }
    }

    /// What the empty field says: that dadi is offline, the short words while the seated row is too narrow for the long ones,
    /// or the placeholder.
    private func prompt(_ place: ComposerPlacement) -> String {
        if !enabled { return "dadi is offline" }
        return !open && place.width < 240 ? brief : placeholder
    }

    /// What waits above the row: the owner's tray, a refused file, the staged files.
    private var waiting: some View {
        VStack(alignment: .leading, spacing: Spacing.x2) {
            tray
            if let problem {
                ProblemLabel(problem)
                    .padding(.horizontal, Spacing.x1)
                    .transition(.opacity)
            }
            if !files.isEmpty {
                FileStrip(files: $files)
                    .transition(.opacity.combined(with: .scale(scale: 0.9, anchor: .bottomLeading)))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { stage.trayHeight = $0 }
        .padding(.bottom, stage.trayHeight > 0 ? Spacing.x2 : 0)
        .animation(reduced ? nil : Motion.settle, value: files)
        .animation(reduced ? nil : Motion.snap, value: problem)
    }

    /// The page under a lifted Talk to Dadi: dimmed as far as the composer has risen and out of reach, and a drag down from
    /// the composer takes the keyboard (and the composer on it) with the finger.
    private func scrim(_ amount: CGFloat, height: CGFloat) -> some View {
        ScrollView {
            Color.clear.frame(height: height + 1)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .background(Color.black.opacity(0.18 * amount))
        .allowsHitTesting(focused)
        .accessibilityHidden(true)
    }
}
