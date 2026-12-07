import CoreGraphics
import UIKit
import Foundation
import Testing
@testable import Khisso

/// The composer's one rule for its bottom edge (on the keyboard with one constant gap, never below where it rests), its
/// two shapes, and the path the carrier rides while the keyboard animates.
struct ComposerPlacementTests {
    private let screen = CGRect(x: 0, y: 0, width: 440, height: 956)
    private let socket = CGRect(x: 21, y: 817, width: 398, height: 48)

    /// The bug of 2026-12-06: too much space between the composer and the keyboard. The gap is one constant, the
    /// system's (the 10 pt under Settings' search field on iOS 26: floating over the keyboard, not on it and not far from it),
    /// and the same from every resting place at every height the keyboard stands at.
    @Test func theGapToTheKeyboardIsOneSmallConstant() {
        #expect(ComposerPlacement.keyboardGap == 10)
        let slot = CGRect(x: 16, y: 860, width: 408, height: 46)
        for top in stride(from: CGFloat(800), through: 300, by: -0.5) {
            for rest in [ComposerPlacement.Rest.dock(socket), .slot(slot), .none] {
                let bottom = ComposerPlacement.bottom(rest: ComposerPlacement.restBottom(rest, screen: screen), keyboardTop: top)
                #expect(top - bottom == ComposerPlacement.keyboardGap)
            }
        }
    }

    /// A keyboard under the resting place (on its way, or dragged down by a finger) leaves the row where it rests, and so
    /// does a keyboard that is not the composer's.
    @Test func itNeverGoesBelowWhereItRests() {
        for top in stride(from: socket.maxY + ComposerPlacement.keyboardGap, through: screen.maxY, by: 1) {
            #expect(ComposerPlacement.bottom(rest: socket.maxY, keyboardTop: top) == socket.maxY)
        }
        #expect(ComposerPlacement.bottom(rest: socket.maxY, keyboardTop: nil) == socket.maxY)
        #expect(ComposerPlacement.restBottom(.none, screen: screen) == screen.maxY)
    }

    @Test func seatedItIsExactlyTheSocketAndLiftedItIsOpen() {
        let seated = ComposerPlacement.shape(rest: .dock(socket), lifted: false, screen: screen)
        #expect(seated.x == socket.minX && seated.width == socket.width && seated.minHeight == socket.height)
        #expect(seated.morph == 0 && seated.presence == 1)
        #expect(ComposerPlacement.restBottom(.dock(socket), screen: screen) == socket.maxY)
        let open = ComposerPlacement.shape(rest: .dock(socket), lifted: true, screen: screen)
        #expect(open.x == ComposerPlacement.margin && open.width == screen.width - 2 * ComposerPlacement.margin)
        #expect(open.morph == 1 && open.presence == 1 && open.minHeight == ComposerPlacement.rowHeight)
    }

    @Test func aSlotKeepsItsShape() {
        let slot = CGRect(x: 300, y: 340, width: 500, height: 46)
        let wide = CGRect(x: 0, y: 0, width: 956, height: 440)
        let rest = ComposerPlacement.shape(rest: .slot(slot), lifted: false, screen: wide)
        #expect(rest == ComposerPlacement.shape(rest: .slot(slot), lifted: true, screen: wide))
        #expect(rest.x == slot.minX && rest.width == slot.width && rest.morph == 1 && rest.presence == 1)
    }

    @Test func withNoRestingPlaceItIsSeenOnlyWhileLifted() {
        #expect(ComposerPlacement.shape(rest: .none, lifted: false, screen: screen).presence == 0)
        #expect(ComposerPlacement.shape(rest: .none, lifted: true, screen: screen).presence == 1)
    }

    /// The path the carrier rides while the keyboard comes up on the system's spring (read on the phone: mass 1, stiffness
    /// 555.0265, damping 47.118, 0.3833 s, 347 pt): at rest until the keyboard reaches the dock, then on the keyboard at the
    /// one gap in every frame, and it only ever rises. The composer parted from the keyboard by up to 91 pt before this.
    @Test func theRideHoldsTheGapInEveryFrame() {
        let flight = KeyboardFlight(from: 347, duration: 0.3833, mass: 1, stiffness: 555.0265, damping: 47.118)
        #expect(flight.offset(after: 0) == 347 && flight.offset(after: 0.3833) == 0)
        var last = CGFloat.infinity
        for step in 0...400 {
            let top = 609 + flight.offset(after: 0.3833 * Double(step) / 400)
            let bottom = ComposerPlacement.bottom(rest: socket.maxY, keyboardTop: top)
            #expect(bottom == min(socket.maxY, top - ComposerPlacement.keyboardGap))
            #expect(bottom <= last)
            last = bottom
        }
        #expect(last == 609 - ComposerPlacement.keyboardGap)
    }

    @Test func aSpringGoesFromNoneToAllOfItsWay() {
        for damping in [20.0, 47.118, 80.0] {
            #expect(KeyboardFlight.response(mass: 1, stiffness: 555.0265, damping: damping, velocity: 0, at: 0) == 0)
            #expect(abs(KeyboardFlight.response(mass: 1, stiffness: 555.0265, damping: damping, velocity: 0, at: 3) - 1) < 0.001)
        }
        let half = KeyboardFlight.response(mass: 1, stiffness: 555.0265, damping: 47.118, velocity: 0, at: 0.0712)
        #expect(abs(half - 0.5) < 0.01)
    }

    /// One driver: the composer never places itself vertically or animates its own shape; the carrier's canvas carries the
    /// glass and the words together, and the row changes shape only in the transaction the carrier opens.
    @Test func onlyTheCarrierMovesTheComposer() throws {
        let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Dadi/Components/Thread")
        let composer = try String(contentsOf: folder.appendingPathComponent("Composer.swift"), encoding: .utf8)
        #expect(!composer.contains("offset(y:") && !composer.contains("keyboardTop"))
        let row = try String(contentsOf: folder.appendingPathComponent("ComposerRow.swift"), encoding: .utf8)
        #expect(!row.contains("value: open") && !row.contains("value: morph") && !row.contains("keyboardTop"))
        let carrier = try String(contentsOf: folder.appendingPathComponent("ComposerCarrier.swift"), encoding: .utf8)
        #expect(carrier.components(separatedBy: "Motion.keyboard").count == 2)
    }
}

/// The carrier lies over the whole screen and takes touches only where the composer is drawn.
@MainActor
@Suite struct ComposerCarrierTouchTests {
    private func carrier(row: CGRect, tray: CGRect = .zero, trayHeight: CGFloat = 0) -> ComposerCarrierView {
        let stage = ComposerStage()
        (stage.rowFrame, stage.trayFrame, stage.trayHeight) = (row, tray, trayHeight)
        let view = ComposerCarrierView(stage: stage)
        view.frame = CGRect(x: 0, y: 0, width: 402, height: 874)
        let canvas = UIView(frame: view.bounds)
        view.addSubview(canvas)
        view.canvas = canvas
        return view
    }

    @Test func theTabButtonBesideTheSocketOfAMinimisedDockIsNotTheComposers() {
        // The dock minimised: the tab button in the corner, the socket beside it on the same line.
        let view = carrier(row: CGRect(x: 92, y: 796, width: 294, height: 48), tray: CGRect(x: 16, y: 796, width: 370, height: 0))
        #expect(view.hitTest(CGPoint(x: 46, y: 820), with: nil) == nil)
        #expect(view.hitTest(CGPoint(x: 200, y: 820), with: nil) != nil)
        #expect(view.hitTest(CGPoint(x: 200, y: 400), with: nil) == nil)
        #expect(view.hitTest(CGPoint(x: 394, y: 820), with: nil) == nil)
    }

    @Test func theTrayTakesTouchesOnlyWhileItHoldsSomething() {
        let row = CGRect(x: 16, y: 500, width: 370, height: 46), tray = CGRect(x: 16, y: 420, width: 370, height: 72)
        #expect(carrier(row: row, tray: tray, trayHeight: 72).hitTest(CGPoint(x: 100, y: 450), with: nil) != nil)
        #expect(carrier(row: row, tray: tray, trayHeight: 0).hitTest(CGPoint(x: 100, y: 450), with: nil) == nil)
    }
}
