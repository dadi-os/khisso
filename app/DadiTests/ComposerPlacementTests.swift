import CoreGraphics
import Testing
@testable import Khisso

/// Where the one composer is for a frame: seated exactly on the dock, flush on the keyboard's top (never under it, never a
/// gap above it), one continuous path between.
struct ComposerPlacementTests {
    private let screen = CGRect(x: 0, y: 0, width: 440, height: 956)
    private let socket = CGRect(x: 21, y: 817, width: 398, height: 48)

    @Test func itSitsExactlyOnTheSocketWhileTheKeyboardIsDown() {
        let place = ComposerPlacement.place(rest: .dock(socket), keyboardTop: nil, screen: screen)
        #expect(CGRect(x: place.x, y: place.bottom - place.minHeight, width: place.width, height: place.minHeight) == socket)
        #expect(place.morph == 0 && place.presence == 1)
    }

    @Test func itEasesOffTheSocketAsTheKeyboardReachesIt() {
        let below = ComposerPlacement.place(rest: .dock(socket), keyboardTop: socket.maxY + ComposerPlacement.ease, screen: screen)
        #expect(below.morph == 0 && below.bottom == socket.maxY)
        let nearing = ComposerPlacement.place(rest: .dock(socket), keyboardTop: socket.maxY, screen: screen)
        #expect(nearing.morph > 0 && nearing.bottom == socket.maxY - ComposerPlacement.ease / 4)
        let clear = ComposerPlacement.place(rest: .dock(socket), keyboardTop: socket.maxY - ComposerPlacement.ease, screen: screen)
        #expect(clear.bottom == socket.maxY - ComposerPlacement.ease)
    }

    @Test func itRidesTheKeyboardAndIsOpenOnceClearOfTheDock() {
        let place = ComposerPlacement.place(rest: .dock(socket), keyboardTop: 620, screen: screen)
        #expect(place.bottom == 620)
        #expect(place.morph == 1 && place.minHeight == ComposerPlacement.rowHeight)
        #expect(place.x == ComposerPlacement.margin && place.width == screen.width - 2 * ComposerPlacement.margin)
    }

    @Test func thePathIsContinuousAndNeverUnderTheKeyboard() {
        var last = ComposerPlacement.place(rest: .dock(socket), keyboardTop: screen.maxY, screen: screen)
        for top in stride(from: screen.maxY, through: 600, by: -1) {
            let place = ComposerPlacement.place(rest: .dock(socket), keyboardTop: top, screen: screen)
            #expect(place.bottom <= top || place.bottom == socket.maxY)
            #expect(abs(place.bottom - last.bottom) <= 1 && abs(place.x - last.x) < 1 && abs(place.width - last.width) < 2)
            #expect(place.morph >= last.morph)
            last = place
        }
    }

    @Test func aSlotKeepsItsShapeAndOnlyRises() {
        let slot = CGRect(x: 300, y: 340, width: 500, height: 46)
        let rest = ComposerPlacement.place(rest: .slot(slot), keyboardTop: nil, screen: CGRect(x: 0, y: 0, width: 956, height: 440))
        let up = ComposerPlacement.place(rest: .slot(slot), keyboardTop: 240, screen: CGRect(x: 0, y: 0, width: 956, height: 440))
        #expect(rest.bottom == slot.maxY && up.bottom == 240)
        #expect(rest.x == up.x && rest.width == up.width && rest.morph == 1 && up.morph == 1)
    }

    @Test func withNoRestingPlaceItIsUnseenUntilTheKeyboardBringsIt() {
        let down = ComposerPlacement.place(rest: .none, keyboardTop: nil, screen: screen)
        #expect(down.presence == 0 && down.bottom > screen.maxY)
        let up = ComposerPlacement.place(rest: .none, keyboardTop: 620, screen: screen)
        #expect(up.presence == 1 && up.bottom == 620)
    }

    /// The bug of 2026-12-05: the row floated a gap above the keyboard. Once it has left the dock it sits exactly on the
    /// keyboard's top at every height the keyboard passes through, whatever moves it (its own curve, a finger, the
    /// predictive bar or the hardware keyboard's shortcut bar changing its height), for every resting place.
    @Test func onceOffTheDockItSitsFlushOnTheKeyboardAtEveryHeight() {
        let slot = CGRect(x: 21, y: 860, width: 398, height: 46)
        for top in stride(from: socket.minY - ComposerPlacement.ease, through: 300, by: -0.5) {
            for rest in [ComposerPlacement.Rest.dock(socket), .slot(slot), .none] {
                #expect(ComposerPlacement.place(rest: rest, keyboardTop: top, screen: screen).bottom == top)
            }
        }
        // A shortcut bar only: the keyboard's top just above the screen's foot.
        #expect(ComposerPlacement.place(rest: .none, keyboardTop: screen.maxY - 55, screen: screen).bottom == screen.maxY - 55)
    }

    /// The bug of 2026-12-05: on the way down the words kept every line until the row had landed, then folded on a spring
    /// of their own. The lines shown follow `morph`, the row's own driver: one line seated, all lines open, continuous and
    /// never growing as the row closes.
    @Test func theWordsFoldWithTheRow() {
        let line: CGFloat = 22, whole: CGFloat = 66
        #expect(ComposerPlacement.shownWords(line: line, whole: whole, morph: 0) == line)
        #expect(ComposerPlacement.shownWords(line: line, whole: whole, morph: 1) == whole)
        #expect(ComposerPlacement.shownWords(line: line, whole: line, morph: 0.5) == line)
        var last = whole
        for top in stride(from: 600, through: socket.maxY + ComposerPlacement.ease, by: 1) {
            let place = ComposerPlacement.place(rest: .dock(socket), keyboardTop: CGFloat(top), screen: screen)
            let shown = ComposerPlacement.shownWords(line: line, whole: whole, morph: place.morph)
            #expect(shown <= last && last - shown < 2)
            last = shown
        }
        #expect(last == line)
    }

    /// The bug of 2026-12-05, measured on the phone: the row was drawn where the keyboard had been a frame before, a strip of
    /// page between them all the way down. The reading leads by one frame at the keyboard's own speed, and never past where
    /// the keyboard is going.
    @Test func theKeyboardIsReadWhereItWillBeDrawn() {
        let frame: CFTimeInterval = 1.0 / 120
        // Falling 30 pt a frame: placed 30 pt further on, clamped at the screen's foot.
        #expect(ComposerPlacement.lead(top: 790, last: 760, elapsed: frame, ahead: frame, full: 546, bottom: 956) == 820)
        #expect(ComposerPlacement.lead(top: 940, last: 900, elapsed: frame, ahead: frame, full: 546, bottom: 956) == 956)
        // Rising: placed ahead, never above the keyboard's full height.
        #expect(ComposerPlacement.lead(top: 600, last: 640, elapsed: frame, ahead: frame, full: 546, bottom: 956) == 560)
        #expect(ComposerPlacement.lead(top: 560, last: 600, elapsed: frame, ahead: frame, full: 546, bottom: 956) == 546)
        // Still, or no time to read a speed from: where it is.
        #expect(ComposerPlacement.lead(top: 546, last: 546, elapsed: frame, ahead: frame, full: 546, bottom: 956) == 546)
        #expect(ComposerPlacement.lead(top: 700, last: 650, elapsed: 0, ahead: frame, full: 546, bottom: 956) == 700)
    }
}

