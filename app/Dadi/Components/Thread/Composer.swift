import SwiftUI

/// Composer is the one message composer: a single view, mounted once over the pages, that Talk to Dadi and every thread
/// write through. It has two places: seated in the dock's socket as the dock's own words, and lifted flush on the keyboard
/// (ComposerPlacement over ComposerStage). It stands at the foot of the carrier's canvas, which the system moves with the
/// keyboard (ComposerCarrier), so the keyboard carries it; and it changes place, shape and words in one transaction on
/// the keyboard's spring, so the glass, the words, the plus and the send button travel as one thing and land when the
/// keyboard lands. A tap on the page above it, or a drag down there, sets it down (ComposerTracker). What waits to go with
/// the message (the owner's `tray`, a refused file, the staged files) sits above it in either place.
///
/// Where there is no dock (landscape) it rests open in the slot a thread keeps at its foot, or unseen at the screen's foot
/// for Talk to Dadi, and rides the keyboard the same way.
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
    /// True while the cursor is wanted in the field; the composer turns it off when the field loses the keyboard.
    @Binding var focusing: Bool
    /// What the owner shows above the row: a quote, a failed send.
    @ViewBuilder let tray: Tray
    /// Sends the message.
    let send: () -> Void

    @FocusState private var focused: Bool
    @ReducedMotion private var reduced
    /// Why the last photo or file was not added.
    @State private var problem: String?

    /// Whether `text` or `files` give a message to send while nothing is `sending`.
    nonisolated static func canSend(text: String, files: Int, sending: Bool) -> Bool {
        !sending && (files > 0 || !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    var body: some View {
        // The carrier's canvas: as large as the screen, its bottom edge on the keyboard's top while the composer is lifted.
        GeometryReader { canvas in
            let screen = CGRect(origin: .zero, size: canvas.size)
            let place = ComposerPlacement.place(rest: stage.rest, keyboardTop: stage.lifted ? stage.keyboardTop : nil, screen: screen)
            VStack(alignment: .leading, spacing: 0) {
                waiting
                    .frame(width: place.openWidth)
                    .offset(x: place.openX)
                row(place, open: place.morph == 1)
                    .frame(width: place.width)
                    .offset(x: place.x)
            }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.canvas)) } action: { stage.frame = $0 }
            .frame(width: screen.width, height: screen.height, alignment: .bottomLeading)
            // Lifted, the canvas's foot is the keyboard's top; seated, the canvas fills the screen and the row rests above its foot.
            .offset(y: stage.lifted ? 0 : place.bottom - screen.maxY)
            .opacity(place.presence)
            .allowsHitTesting(place.presence > 0)
            .accessibilityHidden(place.presence == 0)
        }
        .coordinateSpace(.named(Self.canvas))
        .ignoresSafeArea()
        .onChange(of: focusing, initial: true) { _, now in focused = now }
        .onChange(of: focused) { _, has in if focusing != has { focusing = has } }
    }

    private static var canvas: String { "composer.canvas" }

    private func row(_ place: ComposerPlacement, open: Bool) -> some View {
        ComposerRow(text: $text, files: $files, prompt: prompt(place), label: placeholder.trimmingCharacters(in: CharacterSet(charactersIn: "\u{2026}")), subject: subject,
                    mark: mark, working: working, busy: busy, enabled: enabled, open: open, morph: place.morph, minHeight: place.minHeight, focused: $focused, problem: $problem, send: send)
            .dynamicTypeSize(...(open ? DynamicTypeSize.accessibility5 : .accessibility2))
            .simultaneousGesture(DragGesture(minimumDistance: 16).onEnded { drag in
                // A swipe down on the composer itself sets it down: the keyboard goes on its own curve and carries the row.
                if focused, drag.translation.height > 24, drag.translation.height > abs(drag.translation.width) { focused = false }
            })
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { stage.rowHeight = $0 }
    }

    /// What the empty field says: that dadi is offline, the short words while the seated row is too narrow for the long ones,
    /// or the placeholder.
    private func prompt(_ place: ComposerPlacement) -> String {
        if !enabled { return "dadi is offline" }
        return place.morph < 1 && place.width < 240 ? brief : placeholder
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
}

/// ComposerScrim is the page under a lifted Talk to Dadi: dimmed and out of reach, and a drag down from the composer takes
/// the keyboard (and the composer on it) with the finger.
struct ComposerScrim: View {
    let stage: ComposerStage
    @ReducedMotion private var reduced

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                Color.clear.frame(height: proxy.size.height + 1)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .background(Color.black.opacity(stage.lifted ? 0.18 : 0))
            .allowsHitTesting(stage.lifted)
            .accessibilityHidden(true)
            .animation(reduced ? nil : Motion.keyboard, value: stage.lifted)
        }
    }
}
