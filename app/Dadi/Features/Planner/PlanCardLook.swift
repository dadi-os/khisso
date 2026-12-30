import SwiftUI

/// Where a plan card stands for how it is drawn, from the owner's two answers (is he going, was he there).
enum PlanCardState: Equatable {
    /// Nobody has said whether he is going: the card that still asks.
    case open
    /// He is going, and has not said whether he was there.
    case going
    /// He is not going.
    case declined
    /// He was there, whatever he said about going.
    case attended
    /// He was not there, though he had not said he would stay away.
    case missed

    /// Attendance wins; a plan he stayed away from as he said he would stays declined; otherwise going decides.
    static func of(_ plan: Plan) -> PlanCardState {
        switch (plan.attended, plan.rsvp) {
        case (true?, _): .attended
        case (false?, .no?): .declined
        case (false?, _): .missed
        case (nil, .no?): .declined
        case (nil, .yes?): .going
        case (nil, nil): .open
        }
    }
}

/// How a plan card looks in Day and in the all-day strip, so each answer reads at a glance: a plan nobody has answered is
/// the bright raised card; going is a quiet grey card; not going is grey under diagonal hatching; attended is a sage card
/// with a firm sage rim, a check for its dot and an "Attended" caption where there is room; not attended is a light red
/// card. The plan that is on carries the accent rim over whichever of the first two it is.
struct PlanCardLook: Equatable {
    /// The card's background.
    enum Fill: Equatable { case slab, quiet, attended, missed, none }
    /// The card's outline.
    enum Border: Equatable { case line, now, attended, missed, faint }

    let fill: Fill
    let border: Border
    let lineWidth: CGFloat
    /// Diagonal lines across the card: he is not going.
    let hatched: Bool
    let opacity: Double
    /// The title and its details are written muted.
    let muted: Bool
    /// What the card says about the owner's answer where there is room for it.
    let caption: String?
    /// A check stands in for the tone dot.
    let check: Bool

    init(_ state: PlanCardState, on: Bool = false) {
        switch state {
        case .open: (fill, border, lineWidth, hatched, opacity, muted, caption, check) = (.slab, on ? .now : .line, on ? 1.5 : 1, false, 1, false, nil, false)
        case .going: (fill, border, lineWidth, hatched, opacity, muted, caption, check) = (.quiet, on ? .now : .line, on ? 1.5 : 1, false, 0.8, true, "Going", false)
        case .declined: (fill, border, lineWidth, hatched, opacity, muted, caption, check) = (.none, .faint, 1, true, 0.7, true, "Not going", false)
        case .attended: (fill, border, lineWidth, hatched, opacity, muted, caption, check) = (.attended, .attended, 1.5, false, 1, false, "Attended", true)
        case .missed: (fill, border, lineWidth, hatched, opacity, muted, caption, check) = (.missed, .missed, 1, false, 1, false, "Didn’t attend", false)
        }
    }

    init(_ plan: Plan, state: TimeState) {
        self.init(PlanCardState.of(plan), on: state == .now)
    }

    /// The card stands off the page: only the one that still asks.
    var raised: Bool { fill == .slab }

    var fillColor: Color {
        switch fill {
        case .slab: .slab
        case .quiet: .slabPast
        case .attended: .slabAttended
        case .missed: .lateFill
        case .none: .clear
        }
    }

    var borderColor: Color {
        switch border {
        case .line: .slabLine
        case .now: .slabNow
        case .attended: .slabAttendedLine
        case .missed: .lateLine
        case .faint: .slabDeclined
        }
    }
}

/// Diagonal lines at 45 degrees across a card, 7 pt apart.
private struct Hatching: Shape {
    /// The lines, each rising from the foot of `rect` to its top.
    func path(in rect: CGRect) -> Path {
        var path = Path()
        for x in stride(from: -rect.height, to: rect.width, by: 7) {
            path.move(to: CGPoint(x: x, y: rect.maxY))
            path.addLine(to: CGPoint(x: x + rect.height, y: rect.minY))
        }
        return path
    }
}

extension View {
    /// Draws `look` as this view's card: an opaque bone base, its fill, its hatching, its border and its opacity.
    func planCardSurface(_ look: PlanCardLook, radius: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return background {
            shape.fill(Color.bone.opacity(0.72))
            shape.fill(look.fillColor)
            if look.hatched { Hatching().stroke(Color.slabDeclined, lineWidth: 1).clipShape(shape) }
        }
        .overlay { shape.strokeBorder(look.borderColor, lineWidth: look.lineWidth) }
        .opacity(look.opacity)
    }
}
