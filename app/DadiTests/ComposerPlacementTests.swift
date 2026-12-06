import CoreGraphics
import Testing
@testable import Khisso

/// The composer's two places: seated exactly on the dock, lifted flush on the keyboard's top (never under it, never a gap
/// above it), and the one value that shapes the row and folds its words between them.
struct ComposerPlacementTests {
    private let screen = CGRect(x: 0, y: 0, width: 440, height: 956)
    private let socket = CGRect(x: 21, y: 817, width: 398, height: 48)

    @Test func itSitsExactlyOnTheSocketWhileTheKeyboardIsDown() {
        let place = ComposerPlacement.place(rest: .dock(socket), keyboardTop: nil, screen: screen)
        #expect(CGRect(x: place.x, y: place.bottom - place.minHeight, width: place.width, height: place.minHeight) == socket)
        #expect(place.morph == 0 && place.presence == 1)
    }

    /// The bug of 2026-12-05: the row floated a gap above the keyboard. Lifted, its bottom is the keyboard's top exactly at
    /// every height the keyboard stands at (the shortcut bar of a hardware keyboard included), from every resting place.
    @Test func liftedItSitsFlushOnTheKeyboardFromEveryRestingPlace() {
        let slot = CGRect(x: 16, y: 860, width: 408, height: 46)
        for top in stride(from: socket.maxY, through: 300, by: -0.5) {
            for rest in [ComposerPlacement.Rest.dock(socket), .slot(slot), .none] {
                let place = ComposerPlacement.place(rest: rest, keyboardTop: top, screen: screen)
                #expect(place.bottom == top)
                #expect(place.morph == 1 && place.presence == 1 && place.minHeight == ComposerPlacement.rowHeight)
            }
        }
        let open = ComposerPlacement.place(rest: .dock(socket), keyboardTop: 620, screen: screen)
        #expect(open.x == ComposerPlacement.margin && open.width == screen.width - 2 * ComposerPlacement.margin)
    }

    /// A finger can drag the keyboard under the dock: the row stays at the dock and never follows it off the screen.
    @Test func itNeverGoesBelowWhereItRests() {
        for top in stride(from: socket.maxY, through: screen.maxY, by: 1) {
            #expect(ComposerPlacement.place(rest: .dock(socket), keyboardTop: top, screen: screen).bottom == socket.maxY)
        }
    }

    @Test func aSlotKeepsItsShapeAndOnlyRises() {
        let slot = CGRect(x: 300, y: 340, width: 500, height: 46)
        let rest = ComposerPlacement.place(rest: .slot(slot), keyboardTop: nil, screen: CGRect(x: 0, y: 0, width: 956, height: 440))
        let up = ComposerPlacement.place(rest: .slot(slot), keyboardTop: 240, screen: CGRect(x: 0, y: 0, width: 956, height: 440))
        #expect(rest.bottom == slot.maxY && up.bottom == 240)
        #expect(rest.x == up.x && rest.width == up.width && rest.morph == 1 && up.morph == 1)
    }

    /// With no resting place the row waits unseen at the screen's foot, where the keyboard's top starts from, so the
    /// keyboard carries it flush from its first frame.
    @Test func withNoRestingPlaceItIsUnseenAtTheFootUntilTheKeyboardBringsIt() {
        let down = ComposerPlacement.place(rest: .none, keyboardTop: nil, screen: screen)
        #expect(down.presence == 0 && down.bottom == screen.maxY)
        let up = ComposerPlacement.place(rest: .none, keyboardTop: 620, screen: screen)
        #expect(up.presence == 1 && up.bottom == 620)
    }

    /// The bug of 2026-12-05: the words trailed the composer as it shrank into the dock. Every part of the row that changes
    /// between its two places is a function of the placement alone, so one motion moves them all: the words' window is one
    /// line seated, every line open, and in between exactly by `morph`, never ahead of it or behind.
    @Test func theWordsFoldByTheValueThatShapesTheRow() {
        let (line, whole): (CGFloat, CGFloat) = (22, 66)
        let seated = ComposerPlacement.place(rest: .dock(socket), keyboardTop: nil, screen: screen)
        let lifted = ComposerPlacement.place(rest: .dock(socket), keyboardTop: 609, screen: screen)
        #expect(ComposerPlacement.shownWords(line: line, whole: whole, morph: seated.morph) == line)
        #expect(ComposerPlacement.shownWords(line: line, whole: whole, morph: lifted.morph) == whole)
        var last = line
        for step in 0...100 {
            let morph = CGFloat(step) / 100
            let shown = ComposerPlacement.shownWords(line: line, whole: whole, morph: morph)
            #expect(abs(shown - (line + (whole - line) * morph)) < 0.001)
            #expect(shown >= last)
            last = shown
        }
        #expect(ComposerPlacement.shownWords(line: line, whole: line, morph: 0.5) == line)
        #expect(ComposerPlacement.shownWords(line: 0, whole: whole, morph: 0) == whole)
        #expect(ComposerPlacement.shownWords(line: line, whole: whole, morph: 3) == whole)
    }
}
