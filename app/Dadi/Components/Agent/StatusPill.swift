import SwiftUI

/// What a status pill says it is: the agent working or waiting now, or a block of work that finished or failed.
enum StatusPillKind: Equatable {
    case working, waiting, worked, failed

    /// A pill's height shut, at the default text size, whatever its kind; the scroll-to-newest button shares it so the two
    /// sit level.
    static let height: CGFloat = 32
}

/// StatusPill is the one status pill, in two places: the live pill above a thread's composer (`working`, `waiting`) and every
/// finished "Worked for" or "Failed after" block in the thread. It is Thaali's WorkPill, and its motion is that spec's
/// (thaali src/features/chat/work/WorkPill.md and index.css), value for value: a soft glass capsule 32 pt tall (it grows with
/// the text size), a 1 pt rim, one line of 13 pt (footnote) with its glyph (the three dots, flowing while working and parked
/// while waiting; a sage bolt worked, a warning in the late tone failed), its words and quieter facts, and a caret when it
/// opens. Its corner is half its height, shut or open, and never animates. Working and waiting are one pill whose word fades
/// over a width held for both (`holding`); where the line does not fit, the facts drop before the words cut. Shut, it takes a
/// tap across 44 pt though it is drawn 32.
///
/// A block (`down`) opens as its own card: the capsule takes the column's width at once, and an update later its body
/// unfolds under the face from nothing to its full height over 220 ms (``Fold``, Thaali's grid rows 0fr to 1fr); closing, the
/// body folds first and the capsule narrows when it has. A shut block builds no body. The live pill (`up`) never
/// changes shape: its body is a separate card of the same glass and corner, 8 pt above the capsule, that fades and rises 6 pt
/// over 180 ms. A body is at most `limit` tall and scrolls past that. Reduce Motion: every step at once. Custom because
/// Apple has no status pill; the glass is the system's.
struct StatusPill<Content: View>: View {
    /// Which way an open pill grows: down in the thread under its face, up over the thread above the composer.
    enum Grow {
        case down, up
    }

    let kind: StatusPillKind
    /// The pill's words: "working", "Worked for 3m".
    let label: String
    /// Quieter words after them: " · 6 tool calls · 24k tokens".
    var quiet = ""
    /// What VoiceOver reads for the face.
    var spoken: String?
    /// True while it is open; the caller owns it.
    var open = false
    var grow = Grow.down
    /// The tallest its body is before it scrolls: Thaali's min(60% of the window, 480).
    var limit: CGFloat = 480
    /// Words whose width the face keeps room for, so a change between them ("working", "waiting") moves nothing.
    var holding: [String] = []
    /// Small marks after the words, before the caret: the live pill's browsers and terminals.
    var marks: AnyView?
    /// The open live pill's pinned top, which stays while the body under it scrolls; `bodied` says a body follows it.
    var summary: AnyView?
    var bodied = true
    /// Opens or shuts it; nil when it does not open.
    var toggle: (() -> Void)?
    /// The face's accessibility identifier, for the UI bench.
    var identifier = "status-pill"
    /// What it opens onto, built while it is open.
    @ViewBuilder var content: () -> Content

    @ReducedMotion private var reduced
    @ScaledMetric(relativeTo: .footnote) private var height = StatusPillKind.height
    @ScaledMetric(relativeTo: .footnote) private var markScale = 1.0
    /// The body is built, shut: from its opening until it has folded away or faded. A block's capsule is the column wide
    /// meanwhile.
    @State private var wide = false
    /// The body is unfolded (a block) or shown (the live card).
    @State private var unfolded = false

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: height / 2, style: .continuous) }

    var body: some View {
        Group {
            switch grow {
            case .down:
                VStack(spacing: 0) {
                    faces
                    // Only while the capsule is wide, so a shut pill is exactly its own words wide.
                    if wide {
                        Fold(open: unfolded ? 1 : 0) { VStack(spacing: 0) { Hairline(); panel } }
                            .clipped()
                            .accessibilityHidden(!open)
                            .transition(.identity)
                    }
                }
                .frame(maxWidth: wide ? .infinity : nil)
                .surface(shape, rim: rim, solid: wide)
            case .up:
                faces
                    .surface(shape, rim: rim, solid: false)
                    .overlay(alignment: .bottom) {
                        if wide {
                            // The card stands on the capsule's top edge, 8 pt clear of it, and rises its last 6 pt in.
                            panel
                                .containerRelativeFrame(.horizontal) { width, _ in min(width - 2 * Spacing.x4, 560) }
                                .fixedSize(horizontal: false, vertical: true)
                                .surface(shape, rim: rim, solid: true)
                                .opacity(unfolded ? 1 : 0)
                                .offset(y: (unfolded ? 0 : 6) - height - Spacing.x2)
                                .allowsHitTesting(unfolded)
                                .accessibilityHidden(!unfolded)
                                .transition(.identity)
                        }
                    }
            }
        }
        .background {
            // The shut capsule is drawn 32 pt tall but takes a tap across 44: the bands above and below it open it too.
            if let toggle, !open {
                Color.clear
                    .padding(.vertical, -max(0, (Self.target - height) / 2))
                    .contentShape(.rect)
                    .onTapGesture(perform: toggle)
                    .accessibilityHidden(true)
            }
        }
        .onChange(of: open, initial: true) { was, now in
            if reduced || was == now {
                (wide, unfolded) = (now, now)
            } else if !now {
                unfold(false)
            } else if wide {
                unfold(true)
            } else {
                // This update builds the body shut at the open width; the next (below) unfolds it.
                wide = true
            }
        }
        .onChange(of: wide) { _, now in
            if now, open, !unfolded { unfold(true) }
        }
    }

    /// Unfolds or folds the body on Thaali's ease: 220 ms for a block, 180 ms for the live card. A folded block then narrows
    /// and a hidden live card is let go, unless it was opened again meanwhile.
    private func unfold(_ now: Bool) {
        withAnimation(Motion.eased(grow == .down ? 0.22 : 0.18)) {
            unfolded = now
        } completion: {
            guard !open else { return }
            wide = false
        }
    }

    /// The face with its facts when they fit, else its words alone: the facts drop before the words cut.
    private var faces: some View {
        ViewThatFits(in: .horizontal) {
            head(facts: true)
            head(facts: false)
        }
    }

    /// The least a touch target is tall.
    private static var target: CGFloat { 44 }

    /// The face, a button when the pill opens; a status otherwise.
    @ViewBuilder
    private func head(facts: Bool) -> some View {
        if let toggle {
            Button(action: toggle) { face(facts: facts) }
                .buttonStyle(.plain)
                .accessibilityValue(open ? "Expanded" : "Collapsed")
                .accessibilityIdentifier(identifier)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            face(facts: facts)
                .accessibilityAddTraits(.updatesFrequently)
                .accessibilityIdentifier(identifier)
        }
    }

    private func face(facts: Bool) -> some View {
        // Thaali's face: 13 pt medium words, 7 pt between glyph, words and caret, 14 pt sides (10 pt before the dots).
        HStack(spacing: Spacing.x2 - 1) {
            glyph
            ZStack {
                ForEach(holding, id: \.self) { words(Text($0).fontWeight(.medium)).hidden() }
                words(Text(label).fontWeight(.medium).foregroundStyle(ink) + Text(facts ? quiet : "").foregroundStyle(Color.inkMuted.opacity(0.85)))
                    .id(label)
                    .transition(.opacity)
            }
            if let marks { marks }
            if toggle != nil {
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Color.inkMuted)
                    .rotationEffect(.degrees(open ? 90 : grow == .up ? -90 : 0))
                    .dadiAnimation(Motion.eased(0.18), value: open)
                    .accessibilityHidden(true)
            }
        }
        .padding(.leading, live ? Spacing.x2 + 2 : Spacing.x3 + 2)
        .padding(.trailing, Spacing.x3 + 2)
        .frame(height: height)
        .frame(maxWidth: wide && grow == .down ? .infinity : nil)
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken ?? label)
    }

    /// True for the live pill's kinds, which share one look.
    private var live: Bool { kind == .working || kind == .waiting }

    /// The face's line of type.
    private func words(_ text: Text) -> some View {
        text.font(.footnote).tracking(live ? 0.4 : 0).monospacedDigit().lineLimit(1)
    }

    @ViewBuilder
    private var glyph: some View {
        switch kind {
        case .working, .waiting: ProcessingMark(scale: markScale, parked: kind == .waiting)
        case .worked: Image(systemName: "bolt.fill").font(.caption).foregroundStyle(Color.sage)
        case .failed: Image(systemName: "exclamationmark.triangle.fill").font(.caption).foregroundStyle(Color.lateInk)
        }
    }

    /// What the pill opens onto: the pinned top when it has one, then flat rows on its surface, scrolling past `limit`; the
    /// live card keeps its newest line in view.
    private var panel: some View {
        VStack(spacing: 0) {
            if let summary {
                summary.padding(Spacing.x3).frame(maxWidth: .infinity, alignment: .leading)
                if bodied { Hairline() }
            }
            if bodied {
                ScrollView {
                    content()
                        .padding(Spacing.x3)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .defaultScrollAnchor(grow == .up ? .bottom : .top)
                .scrollBounceBehavior(.basedOnSize)
                .frame(maxHeight: limit)
            }
        }
    }

    private var ink: Color {
        switch kind {
        case .working, .waiting: .sageText
        case .worked: .ink
        case .failed: .lateInk
        }
    }

    private var rim: Color {
        switch kind {
        case .failed: Color.lateInk.opacity(0.45)
        case .working, .waiting, .worked: Color.sageLine.opacity(0.6)
        }
    }
}

/// Fold shows the top `open` share of its content: nothing at 0, all of it at 1, with the content laid out at its full
/// height throughout, so a body unfolds from under its header (Thaali's grid rows from 0fr to 1fr). The caller clips it.
struct Fold: Layout {
    /// The share shown, 0 to 1.
    var open: CGFloat

    /// The share shown, which animates.
    var animatableData: CGFloat {
        get { open }
        set { open = newValue }
    }

    /// The content's width and the shown share of its height.
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let view = subviews.first else { return .zero }
        let size = view.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        return CGSize(width: size.width, height: size.height * open)
    }

    /// The content at the top, at its full height.
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(width: bounds.width, height: nil))
    }
}

private extension View {
    /// The pill's surface: its shape, rim, glass (nearly solid when it is a card) and shadow.
    func surface(_ shape: RoundedRectangle, rim: Color, solid: Bool) -> some View {
        clipShape(shape)
            .overlay(shape.strokeBorder(rim, lineWidth: 1))
            .glassEffect(.regular.tint(Color.bone.opacity(solid ? 0.92 : 0.6)), in: shape)
            .shadow(color: .black.opacity(0.08), radius: 8, y: 3)
    }
}
