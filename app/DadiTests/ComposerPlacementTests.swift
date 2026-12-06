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
}
