import SwiftUI
import UIKit

/// ComposerStage is what the one composer, the dock and the open thread share. The tracker writes where the dock's socket and
/// the keyboard are on screen on every frame they move (ComposerTracker); a thread with no dock under it (landscape) writes
/// the slot at its foot; the composer writes back what a page needs to keep clear of it. The per-frame values are read only
/// by the composer, so nothing else is re-evaluated while it moves.
@MainActor
@Observable
final class ComposerStage {
    /// The dock's socket (the tab bar accessory's capsule) on screen, as drawn this frame; nil while there is no dock.
    var socket: CGRect?
    /// The keyboard's top edge on screen, as drawn this frame; nil while the keyboard is down.
    var keyboardTop: CGFloat?
    /// True from the moment the keyboard is asked up until it is asked down: where it is going, not where it is drawn.
    var keyboardUp = false
    /// The keyboard's top edge once it is all the way up, from its last announced frame; a drag moves `keyboardTop` off it.
    var keyboardFull: CGFloat?
    /// True from a touch that sets the composer down until the field has let the keyboard go: the plus goes in first.
    var leaving = false
    /// Where the composer rests at the foot of a page that has no dock under it, written by that page.
    var slot: CGRect?
    /// True while the composer is out of its resting place on the keyboard, so a page keeps room for it.
    var lifted = false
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

    /// True while the keyboard stands all the way up and still: not on its way in or out, and not under a finger.
    var keyboardOut: Bool {
        guard let keyboardTop, let keyboardFull else { return false }
        return keyboardTop <= keyboardFull + 2
    }

    /// The room a page keeps above its own bottom for the composer: the tray always, the row too while it is on the keyboard.
    var reserve: CGFloat {
        (trayHeight > 0 ? trayHeight + Spacing.x2 : 0) + (lifted ? rowHeight + ComposerPlacement.gap : 0)
    }

    /// How far above the keyboard a downward drag takes hold of it: the composer's own height, so the finger meets the
    /// composer, not the keys.
    var dismissPadding: CGFloat { lifted ? rowHeight : 0 }
}

/// ComposerPlacement is where the composer's row is for one frame: a pure function of where it rests and where the keyboard
/// is. The row stays in its resting place until the keyboard's top reaches it, then rides flush on the keyboard's top (no
/// gap: the keyboard's glass and the row read as one surface, as the system's own composers do); over the first
/// `landing` points of that ride it changes from the dock socket's shape to its open shape, and back over the last points
/// on the way down. Every value follows position, never time, so a finger moving the keyboard moves all of it.
struct ComposerPlacement: Equatable {
    /// Where the composer rests while the keyboard is down.
    enum Rest: Equatable {
        /// In the dock's socket, drawn by the system's glass.
        case dock(CGRect)
        /// In a page's own slot, open.
        case slot(CGRect)
        /// Nowhere: below the screen until the keyboard brings it.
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
    /// The ride over which the row changes shape.
    static let landing: CGFloat = 64
    /// The reach either side of the socket over which the row eases off it and settles back onto it.
    static let ease: CGFloat = 24
    /// How far the dock's glass capsule reaches beyond its content on every side.
    static let socketOutset: CGFloat = 0

    /// Where the keyboard's top will be `ahead` seconds from now, read from where it is drawn now (`top`) and was `elapsed`
    /// seconds ago (`last`): what is placed from a reading is drawn a frame later, so the row is placed where the keyboard
    /// will be on that frame. Never past where the keyboard is going: `full` (its top all the way up) on the way up, `bottom`
    /// (the screen's foot) on the way down; still, it is where it is.
    static func lead(top: CGFloat, last: CGFloat, elapsed: CFTimeInterval, ahead: CFTimeInterval, full: CGFloat, bottom: CGFloat) -> CGFloat {
        guard elapsed > 0, ahead > 0, abs(top - last) > 0.05 else { return top }
        let next = top + (top - last) / CGFloat(elapsed) * CGFloat(ahead)
        return top > last ? min(next, bottom) : max(next, min(full, top))
    }

    /// How much of the words the field shows: one line seated, every line open, and in between by `morph`, the value that
    /// places and shapes the row, so the words fold with the glass frame by frame. Zero heights (not yet measured) show the
    /// words whole.
    static func shownWords(line: CGFloat, whole: CGFloat, morph: CGFloat) -> CGFloat {
        let seated = line > 0 ? min(line, whole) : whole
        return seated + (whole - seated) * min(1, max(0, morph))
    }

    /// The placement for `rest` with the keyboard's top at `keyboardTop` (nil while it is down or belongs to another field),
    /// on a screen `screen` in the same coordinates.
    static func place(rest: Rest, keyboardTop: CGFloat?, screen: CGRect) -> ComposerPlacement {
        let openWidth = min(screen.width - 2 * margin, maxWidth)
        let openX = screen.midX - openWidth / 2
        let ceiling = keyboardTop ?? .infinity
        switch rest {
        case .dock(let socket):
            // How far the keyboard would lift the row, eased near the socket so the row leaves it and settles onto it
            // without a corner in its path (never lower than the keyboard allows).
            let lift = socket.maxY - ceiling
            let rise = lift >= ease ? lift : lift <= -ease ? 0 : (lift + ease) * (lift + ease) / (4 * ease)
            let bottom = socket.maxY - rise
            let ride = min(1, rise / landing)
            let morph = ride * ride * (3 - 2 * ride)
            return ComposerPlacement(x: socket.minX + (openX - socket.minX) * morph, width: socket.width + (openWidth - socket.width) * morph, bottom: bottom,
                                     minHeight: socket.height + (rowHeight - socket.height) * morph, openX: openX, openWidth: openWidth, morph: morph, presence: 1)
        case .slot(let slot):
            return ComposerPlacement(x: slot.minX, width: slot.width, bottom: min(slot.maxY, ceiling), minHeight: rowHeight, openX: slot.minX, openWidth: slot.width, morph: 1, presence: 1)
        case .none:
            let bottom = min(screen.maxY + landing, ceiling)
            return ComposerPlacement(x: openX, width: openWidth, bottom: bottom, minHeight: rowHeight, openX: openX, openWidth: openWidth, morph: 1,
                                     presence: min(1, max(0, (screen.maxY + landing - bottom) / landing)))
        }
    }
}
