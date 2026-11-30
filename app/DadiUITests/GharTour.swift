import XCTest

/// Ghar on real data, read-only (`TEST=GharTour/testGhar sim-live.sh <dir>`): the page, the glass menu that chooses what it shows
/// (open, then a tag chosen), the system context menu lifted from a light, and that light's sheet. Nothing here switches a
/// light, so the run sends no write.
@MainActor
final class GharTour: XCTestCase {
    private var app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-liveReadOnly"]
    }

    override func tearDown() { XCUIDevice.shared.appearance = .light }

    private func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func settle(_ seconds: TimeInterval = 1.5) { Thread.sleep(forTimeInterval: seconds) }

    private func need(_ element: XCUIElement, _ what: String) {
        guard element.waitForExistence(timeout: 20) else {
            shot("FAILED-\(what)")
            XCTFail("missing: \(what)")
            return
        }
    }

    private func open() {
        app.launch()
        need(app.tabBars.firstMatch, "the tab bar")
        settle(3)
        app.tabBars.buttons["Ghar"].firstMatch.tap()
        settle(3)
    }

    private func tour(_ suffix: String) {
        open()
        shot("ghar\(suffix)")
        let menu = app.windows.firstMatch.buttons["Show"].firstMatch
        need(menu, "the Show menu")
        menu.tap()
        settle()
        shot("ghar-menu\(suffix)")
        let tag = app.buttons.matching(NSPredicate(format: "label CONTAINS '/'")).element(boundBy: 1)
        if tag.waitForExistence(timeout: 3) {
            tag.tap()
            settle(2)
            shot("ghar-tag\(suffix)")
        } else {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)).tap()
        }
        let pebble = app.windows.firstMatch.buttons.matching(identifier: "light-pebble").firstMatch
        need(pebble, "a light pebble")
        pebble.press(forDuration: 1.2)
        settle()
        shot("ghar-hold\(suffix)")
        let settings = app.buttons["Light settings"].firstMatch
        if settings.waitForExistence(timeout: 3) {
            settings.tap()
            settle(2)
            shot("ghar-sheet\(suffix)")
        }
    }

    func testGhar() { tour("") }

    func testGharDark() {
        XCUIDevice.shared.appearance = .dark
        tour("-dark")
    }
}
