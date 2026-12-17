import SwiftUI

/// What a status pill says it is: the agent working or waiting now, or a block of work that finished or failed.
enum StatusPillKind: Equatable {
    case working, waiting, worked, failed

    /// A pill's height shut, at the default text size, whatever its kind; the scroll-to-newest button shares it so the two
    /// sit level.
    static let height: CGFloat = 32
}

/// StatusPill is the one status pill, in two places: the live pill above a thread's composer (`working`, `waiting`) and every
/// finished "Worked for" or "Failed after" block in the thread (Thaali's WorkPill, its spec in thaali
/// src/features/chat/work/WorkPill.md). Khisso's status pill is the reference look and the blocks take it: a soft glass capsule
/// 32 pt tall (it grows with the text size), a 1 pt rim, one line of 13 pt (footnote) with its glyph (the three dots,
/// flowing while working and parked while waiting; a sage bolt worked, a warning in the late tone failed), its words and
/// quieter facts, and a chevron when it opens. Working and waiting are one pill: the same sage capsule, never a muted or
/// separate one, whose dots glide between the two poses and whose word fades over a width held for both (`holding`), so
/// nothing around it moves; where the line does not fit, the facts drop before the words cut. Shut, it takes a tap across
/// 44 pt though it is drawn 32. A tap opens it: a block grows out to the sides and down to the column's width, the live pill grows
/// up over the thread with its face staying where it was; corners ease from the capsule to 18 pt and the content fades in
/// under (or over) a hairline (WorkBody). It has no hold: a menu of figures is not a menu. Custom because Apple has no
/// status pill; the glass is the system's.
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
    /// True while it is open; the caller owns it, so a block stays open by its id.
    var open = false
    var grow = Grow.down
    /// The widest it opens; the column's width when nil.
    var maxOpen: CGFloat?
    /// Words whose width the face keeps room for, so a change between them ("working", "waiting") moves nothing.
    var holding: [String] = []
    /// Opens or shuts it; nil when it does not open.
    var toggle: (() -> Void)?
    /// The face's accessibility identifier, for the UI bench.
    var identifier = "status-pill"
    /// What it opens onto, built only while open.
    @ViewBuilder var content: () -> Content

    /// The open pill's corner radius.
    static var openRadius: CGFloat { 18 }

    @ScaledMetric(relativeTo: .footnote) private var height = StatusPillKind.height
    @ScaledMetric(relativeTo: .footnote) private var markScale = 1.0

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: open ? Self.openRadius : height / 2, style: .continuous) }

    var body: some View {
        VStack(spacing: 0) {
            if open && grow == .up { panel; Hairline() }
            // The facts drop before the words cut: the face with them when it fits, else the words alone.
            ViewThatFits(in: .horizontal) {
                head(facts: true)
                head(facts: false)
            }
            if open && grow == .down { Hairline(); panel }
        }
        .frame(maxWidth: open ? (maxOpen ?? .infinity) : nil)
        .clipShape(shape)
        .overlay(shape.strokeBorder(rim, lineWidth: 1))
        .glassEffect(.regular.tint(Color.bone.opacity(open ? 0.92 : 0.6)), in: shape)
        .shadow(color: .black.opacity(0.08), radius: 8, y: 3)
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
            if toggle != nil {
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Color.inkMuted)
                    .rotationEffect(.degrees(open ? 90 : grow == .up ? -90 : 0))
                    .accessibilityHidden(true)
            }
        }
        .padding(.leading, live ? Spacing.x2 + 2 : Spacing.x3 + 2)
        .padding(.trailing, Spacing.x3 + 2)
        .frame(height: height)
        .frame(maxWidth: open ? .infinity : nil)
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

    /// What the pill opens onto, under (or over) the hairline, flat rows on the pill's surface.
    private var panel: some View {
        content()
            .padding(.horizontal, Spacing.x3)
            .padding(.vertical, Spacing.x3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .transition(.opacity)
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
