import SwiftUI
import UIKit

/// ComposerStage is what the one composer, the dock and the open thread share. The tracker writes where the dock's socket
/// is drawn on every frame it moves (ComposerTracker); the carrier writes whether the composer is lifted on the keyboard
/// and where the keyboard's top is headed, each time the system announces the keyboard (ComposerCarrier); a thread with no
/// dock under it (landscape) writes the slot at its foot; the composer writes back what a page needs to keep clear of it.
@MainActor
@Observable
final class ComposerStage {
    /// The dock's socket (the tab bar accessory's capsule) on screen, as drawn this frame; nil while there is no dock.
    var socket: CGRect?
    /// The keyboard's top edge on screen once it is all the way up, from the moment it is asked up until it is asked down:
    /// where it is going, not where it is drawn. Nil while it is down or on its way down.
    var keyboardTop: CGFloat?
    /// Where the composer rests at the foot of a page that has no dock under it, written by that page.
    var slot: CGRect?
    /// True while the composer is out of its resting place on the keyboard (its own field holds the keyboard, or the
    /// keyboard has not set it down yet), so a page keeps room for it.
    var lifted = false
    /// The composer's row and the tray above it on the carrier's canvas, each where it is drawn: touches outside them are
    /// the page's and the dock's (the tab button beside the socket when the tab bar is minimised).
    @ObservationIgnored var rowFrame = CGRect.zero
    @ObservationIgnored var trayFrame = CGRect.zero
    /// The composer's row and the tray above it, as tall as they are now.
    var rowHeight: CGFloat = ComposerPlacement.rowHeight
    var trayHeight: CGFloat = 0

    /// The view that stands in the dock's socket, which the tracker reads as drawn.
    @ObservationIgnored weak var socketView: UIView?
    /// Starts the tracker reading again: called by whatever knows the socket or the keyboard is about to move.
    @ObservationIgnored var wake: () -> Void = {}

    /// Where the composer rests while the keyboard is down: in the dock, in a page's slot, or nowhere (off screen).
    var rest: ComposerPlacement.Rest {
        if let socket { return .dock(socket) }
        if let slot { return .slot(slot) }
        return .none
    }

    /// The room a page keeps above its own bottom for the composer: the tray always, the row too while it is on the keyboard.
    var reserve: CGFloat {
        (trayHeight > 0 ? trayHeight + Spacing.x2 : 0) + (lifted ? rowHeight + ComposerPlacement.gap + ComposerPlacement.keyboardGap : 0)
    }

    /// Whether a touch at `point` on the carrier's canvas is the composer's: on its row, or on its tray while it has one.
    func holds(_ point: CGPoint) -> Bool {
        rowFrame.contains(point) || (trayHeight > 0 && trayFrame.contains(point))
    }

    /// How far above the keyboard a downward drag takes hold of it: the composer's own height, so the finger meets the
    /// composer, not the keys.
    var dismissPadding: CGFloat { lifted ? rowHeight : 0 }
}

/// ComposerPlacement is the composer's geometry, as pure functions of where it rests and where the keyboard is.
///
/// Its bottom edge has one rule, `bottom`: on the keyboard's top with `keyboardGap` between them, and never below where it
/// rests. The carrier holds the composer to that rule in every frame (ComposerCarrier), so the keyboard picks the composer
/// up from where it rests, carries it, and sets it back down there. Its shape has two states, seated in the dock's socket
/// or open (`shape`), and changes between them in one transaction on the keyboard's spring.
struct ComposerPlacement: Equatable {
    /// Where the composer rests while the keyboard is down.
    enum Rest: Equatable {
        /// In the dock's socket, drawn by the system's glass.
        case dock(CGRect)
        /// In a page's own slot, open.
        case slot(CGRect)
        /// Nowhere: unseen at the screen's foot until the keyboard brings it.
        case none
    }

    /// The row's leading edge, width and least height.
    var x: CGFloat
    var width: CGFloat
    var minHeight: CGFloat
    /// The leading edge and width of the open row, which the tray keeps.
    var openX: CGFloat
    var openWidth: CGFloat
    /// 0 seated in the dock, 1 open.
    var morph: CGFloat
    /// 0 unseen, 1 present: a composer with no resting place is seen only while it is lifted.
    var presence: CGFloat

    /// The one space between the composer's glass and the keyboard's top edge, in every place and at every height of the
    /// composer. The system's own: what iOS 26 leaves between a floating field and the keyboard (Settings' search field,
    /// measured edge to edge, 2026-12-07).
    static let keyboardGap: CGFloat = 10
    /// The space between the row and what is above it, which a page keeps clear.
    static let gap: CGFloat = Spacing.x2
    /// The open row's least height and the margin beside it.
    static let rowHeight: CGFloat = 46
    static let margin: CGFloat = Spacing.x4
    /// The widest the open row grows.
    static let maxWidth: CGFloat = 680

    /// The row's bottom edge with the keyboard's top at `keyboardTop` (nil while the keyboard is not the composer's) and its
    /// resting place's bottom at `rest`: `keyboardGap` above the keyboard, and never below where it rests.
    static func bottom(rest: CGFloat, keyboardTop: CGFloat?) -> CGFloat {
        guard let keyboardTop else { return rest }
        return min(rest, keyboardTop - keyboardGap)
    }

    /// The bottom edge of the resting place `rest` on a screen `screen`: with no resting place, the screen's foot.
    static func restBottom(_ rest: Rest, screen: CGRect) -> CGFloat {
        switch rest {
        case .dock(let socket): socket.maxY
        case .slot(let slot): slot.maxY
        case .none: screen.maxY
        }
    }

    /// The row's shape resting at `rest`, seated or `lifted` on the keyboard, on a screen `screen`.
    static func shape(rest: Rest, lifted: Bool, screen: CGRect) -> ComposerPlacement {
        let openWidth = min(screen.width - 2 * margin, maxWidth)
        let openX = screen.midX - openWidth / 2
        switch rest {
        case .dock(let socket) where !lifted:
            return ComposerPlacement(x: socket.minX, width: socket.width, minHeight: socket.height, openX: openX, openWidth: openWidth, morph: 0, presence: 1)
        case .slot(let slot):
            return ComposerPlacement(x: slot.minX, width: slot.width, minHeight: rowHeight, openX: slot.minX, openWidth: slot.width, morph: 1, presence: 1)
        case .dock, .none:
            return ComposerPlacement(x: openX, width: openWidth, minHeight: rowHeight, openX: openX, openWidth: openWidth, morph: 1, presence: lifted || rest != .none ? 1 : 0)
        }
    }
}
