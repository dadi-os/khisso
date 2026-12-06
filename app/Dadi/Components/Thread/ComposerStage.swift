import SwiftUI
import UIKit

/// ComposerStage is what the one composer, the dock and the open thread share. The tracker writes where the dock's socket
/// is drawn on every frame it moves (ComposerTracker); the carrier writes where the keyboard's top is headed and whether
/// the composer is lifted on it, each time the system announces the keyboard (ComposerCarrier); a thread with no dock
/// under it (landscape) writes the slot at its foot; the composer writes back what a page needs to keep clear of it.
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
    /// The composer, tray included, on the carrier's canvas: touches outside it are the page's.
    @ObservationIgnored var frame = CGRect.zero
    /// The composer's row and the tray above it, as tall as they are now.
    var rowHeight: CGFloat = ComposerPlacement.rowHeight
    var trayHeight: CGFloat = 0

    /// The view that stands in the dock's socket, which the tracker reads as drawn.
    @ObservationIgnored weak var socketView: UIView?
    /// Starts the tracker reading again: called by whatever knows the socket or the keyboard is about to move.
    @ObservationIgnored var wake: () -> Void = {}

    /// Where the composer rests while the keyboard is down: in the dock, in a page's slot, or nowhere (off screen).
    var rest: ComposerPlacement.Rest {
        if let socket { return .dock(socket.insetBy(dx: -ComposerPlacement.socketOutset, dy: -ComposerPlacement.socketOutset)) }
        if let slot { return .slot(slot) }
        return .none
    }

    /// The room a page keeps above its own bottom for the composer: the tray always, the row too while it is on the keyboard.
    var reserve: CGFloat {
        (trayHeight > 0 ? trayHeight + Spacing.x2 : 0) + (lifted ? rowHeight + ComposerPlacement.gap : 0)
    }

    /// How far above the keyboard a downward drag takes hold of it: the composer's own height, so the finger meets the
    /// composer, not the keys.
    var dismissPadding: CGFloat { lifted ? rowHeight : 0 }
}

/// ComposerPlacement is where the composer's row is in one of its two places: seated where it rests, or lifted flush on
/// the keyboard's top (no gap: the keyboard's glass and the row read as one surface, as the system's own composers do).
/// It is a pure function of where the row rests and where the keyboard's top is. The system carries the row with the
/// keyboard (ComposerCarrier) and the row changes place and shape in one transaction on the keyboard's spring, so
/// everything here, and every shape of the row that follows `morph`, travels on that one motion: nothing is placed frame
/// by frame from a reading, and nothing rides a spring of its own.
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

    /// The row's leading edge, width, bottom edge and least height on screen.
    var x: CGFloat
    var width: CGFloat
    var bottom: CGFloat
    var minHeight: CGFloat
    /// The leading edge and width of the open row, which the tray keeps.
    var openX: CGFloat
    var openWidth: CGFloat
    /// 0 seated in the dock, 1 open.
    var morph: CGFloat
    /// 0 unseen, 1 present: a composer with no resting place comes into view as it rises.
    var presence: CGFloat

    /// The space between the row and what is above it (a page keeps it clear); the row has none below it on the keyboard.
    static let gap: CGFloat = Spacing.x2
    /// The open row's least height and the margin beside it.
    static let rowHeight: CGFloat = 46
    static let margin: CGFloat = Spacing.x4
    /// The widest the open row grows.
    static let maxWidth: CGFloat = 680
    /// How far the dock's glass capsule reaches beyond its content on every side.
    static let socketOutset: CGFloat = 0

    /// How much of the words the field shows: one line seated, every line open, and in between by `morph`, the value that
    /// shapes the row, so the words fold with the glass on the one motion. Zero heights (not yet measured) show the words
    /// whole.
    static func shownWords(line: CGFloat, whole: CGFloat, morph: CGFloat) -> CGFloat {
        let seated = line > 0 ? min(line, whole) : whole
        return seated + (whole - seated) * min(1, max(0, morph))
    }

    /// The placement for `rest` with the keyboard's top at `keyboardTop` (nil while it is down or belongs to another field),
    /// on a screen `screen` in the same coordinates. Lifted, the row's bottom is the keyboard's top exactly, and never below
    /// where it rests, so a finger that drags the keyboard under the dock leaves the row at the dock.
    static func place(rest: Rest, keyboardTop: CGFloat?, screen: CGRect) -> ComposerPlacement {
        let openWidth = min(screen.width - 2 * margin, maxWidth)
        let openX = screen.midX - openWidth / 2
        switch rest {
        case .dock(let socket):
            guard let keyboardTop else {
                return ComposerPlacement(x: socket.minX, width: socket.width, bottom: socket.maxY, minHeight: socket.height, openX: openX, openWidth: openWidth, morph: 0, presence: 1)
            }
            return ComposerPlacement(x: openX, width: openWidth, bottom: min(keyboardTop, socket.maxY), minHeight: rowHeight, openX: openX, openWidth: openWidth, morph: 1, presence: 1)
        case .slot(let slot):
            return ComposerPlacement(x: slot.minX, width: slot.width, bottom: min(slot.maxY, keyboardTop ?? .infinity), minHeight: rowHeight, openX: slot.minX, openWidth: slot.width, morph: 1, presence: 1)
        case .none:
            return ComposerPlacement(x: openX, width: openWidth, bottom: keyboardTop ?? screen.maxY, minHeight: rowHeight, openX: openX, openWidth: openWidth, morph: 1, presence: keyboardTop == nil ? 0 : 1)
        }
    }
}
