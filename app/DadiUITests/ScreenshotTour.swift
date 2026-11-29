import XCTest

/// Read-only tour of the installed app against live data: navigates and opens drawers only, then attaches a screenshot per screen.
@MainActor
final class ScreenshotTour: XCTestCase {
    private var app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    private func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func need(_ element: XCUIElement, _ what: String, timeout: TimeInterval = 15) {
        guard element.waitForExistence(timeout: timeout) else {
            shot("FAILED-\(what)")
            XCTFail("missing: \(what)")
            return
        }
    }

    private func note(_ name: String, _ text: String) {
        let attachment = XCTAttachment(string: text)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func settle(_ seconds: TimeInterval = 1.5) { Thread.sleep(forTimeInterval: seconds) }

    private func tab(_ name: String) {
        let item = app.tabBars.buttons[name].firstMatch
        need(item, "tab \(name)")
        item.tap()
        settle()
    }

    private func launch() {
        app.launch()
        if !app.tabBars.firstMatch.waitForExistence(timeout: 60) {
            shot("connecting-stuck")
            XCTFail("tab bar never appeared within 60 s")
            return
        }
        settle(3)
    }

    func testConnectingScreen() {
        app.launchArguments = ["-holdConnecting"]
        app.launch()
        settle(2)
        let mark = app.staticTexts["connecting-wordmark"]
        need(mark, "connecting wordmark", timeout: 10)
        shot("connecting")
        let forget = app.buttons["connecting-forget"]
        need(forget, "Forget this device button", timeout: 15)
        let shown = expectation(for: NSPredicate(format: "isHittable == true"), evaluatedWith: forget)
        wait(for: [shown], timeout: 20)
        settle(1)
        shot("connecting-forget")
        let note = XCTAttachment(string: "screen=\(app.windows.firstMatch.frame) mark=\(mark.frame) forget=\(forget.frame) hittable=\(forget.isHittable)")
        note.name = "connecting-frames"
        note.lifetime = .keepAlways
        add(note)
    }

    /// The simulator tour over real data (`-liveReadOnly`: the app refuses every write); khisso-tools/sim-live.sh runs it.
    func testLive() {
        app.launchArguments = ["-liveReadOnly"]
        launch()
        tab("Agents")
        shot("live-agents")
        let card = app.buttons["agent-card"].firstMatch
        need(card, "first agent card")
        card.tap()
        need(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Message '")).firstMatch, "the thread's message bar")
        settle(10)
        shot("live-thread")
        XCTAssertGreaterThan(app.scrollViews.element(boundBy: 1).staticTexts.count, 0, "the opened thread laid out no messages")
        app.scrollViews.firstMatch.swipeDown(velocity: .fast)
        settle(2)
        shot("live-thread-up")
        tab("Agents")
        tab("Planner")
        settle(3)
        shot("live-planner-day")
        tab("Ghar")
        settle(2)
        shot("live-ghar")
        tab("Chaavi")
        settle(2)
        shot("live-chaavi")
        tab("System")
        settle(3)
        shot("live-system")
        app.swipeUp()
        settle()
        shot("live-system-lower")
    }

    /// Landscape on real data (`TEST=testLandscape sim-live.sh`): every tab turns with its tab bar still there and still
    /// selected, the Planner's Someday sheet stays open through a turn each way, and the Agents search takes the keyboard.
    func testLandscape() {
        app.launchArguments = ["-liveReadOnly"]
        launch()
        XCUIDevice.shared.orientation = .landscapeLeft
        settle(3)
        for name in ["Agents", "Planner", "Ghar", "Chaavi", "System"] {
            tab(name)
            settle(2)
            shot("landscape-\(name.lowercased())")
            XCTAssertTrue(app.tabBars.buttons[name].firstMatch.isSelected, "\(name) is not the selected tab in landscape")
        }
        tab("Planner")
        let someday = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Someday'")).firstMatch
        need(someday, "Someday button")
        someday.tap()
        settle(3)
        shot("landscape-someday")
        XCUIDevice.shared.orientation = .portrait
        settle(3)
        shot("portrait-someday-after-turn")
        XCTAssertTrue(app.staticTexts["Someday"].firstMatch.exists, "the Someday sheet closed when the phone turned upright")
        XCTAssertTrue(app.tabBars.buttons["Planner"].firstMatch.isSelected, "the tab changed when the phone turned upright")
        XCUIDevice.shared.orientation = .landscapeLeft
        settle(3)
        XCTAssertTrue(app.staticTexts["Someday"].firstMatch.exists, "the Someday sheet closed when the phone turned to landscape")
        shot("landscape-someday-after-turn")
        XCUIDevice.shared.orientation = .portrait
        settle(2)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)).press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.98)))
        settle(2)
        tab("Agents")
        let search = app.searchFields["Search agents"].firstMatch
        need(search, "Search agents")
        search.tap()
        settle(1)
        XCTAssertTrue(app.keyboards.firstMatch.exists, "tapping Search agents brought up no keyboard")
        shot("agents-search-keyboard")
    }

    /// The Agents surface on real data (`TEST=testAgents sim-live.sh`): holding a card offers its menu, the long thread opens
    /// with text, and the composer survives its plus and closes cleanly. Each step leaves a shot; a missing menu or composer fails.
    func testAgents() {
        app.launchArguments = ["-liveReadOnly"]
        launch()
        tab("Agents")
        shot("agents-list")
        let card = app.buttons["agent-card"].firstMatch
        need(card, "first agent card")
        card.press(forDuration: 1.0)
        shot("agents-hold")
        XCTAssertTrue(app.buttons["Agent details"].waitForExistence(timeout: 3), "holding an agent card offered no menu")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.06)).tap()
        settle()
        let search = app.searchFields["Search agents"].firstMatch
        need(search, "Search agents")
        search.tap()
        settle(1)
        note("search-focus", "keyboard after tapping search: \(app.keyboards.firstMatch.exists)")
        shot("agents-search-tapped")
        app.scrollViews.firstMatch.swipeDown()
        settle()
        let long = app.buttons.matching(NSPredicate(format: "identifier == 'agent-card' AND label BEGINSWITH 'fliks-gg-project-manager'")).firstMatch
        need(long, "the fliks agent card")
        long.tap()
        for frame in 1...4 { shot("thread-open-\(frame)") }
        let bar = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Message '")).firstMatch
        need(bar, "the thread's message bar")
        settle(2)
        shot("thread-open-settled")
        let held = app.staticTexts.allElementsBoundByIndex.first { $0.label.count > 40 && $0.frame.minY > 250 && $0.frame.maxY < 600 && $0.isHittable }
        need(held ?? app.staticTexts.firstMatch, "a message in the middle of the thread", timeout: 5)
        held?.press(forDuration: 1.0)
        shot("thread-hold")
        XCTAssertTrue(app.buttons["Reply"].waitForExistence(timeout: 3), "holding a message offered no menu")
        app.buttons["Reply"].firstMatch.tap()
        settle()
        shot("thread-reply")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)).tap()
        settle()
        bar.tap()
        settle(1)
        shot("composer-open")
        let plus = app.buttons["Add a photo or file"].firstMatch
        need(plus, "the composer's plus")
        plus.tap()
        shot("composer-plus-1")
        settle(0.6)
        shot("composer-plus-2")
        XCTAssertTrue(app.buttons["Camera"].exists, "the plus showed no menu")
        XCTAssertTrue(app.keyboards.firstMatch.exists, "the keyboard went down when the plus was tapped")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)).tap()
        settle(0.6)
        shot("composer-plus-dismissed")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)).tap()
        for frame in 1...3 { shot("composer-close-\(frame)") }
        settle()
        shot("composer-closed")
        XCTAssertFalse(app.keyboards.firstMatch.exists, "tapping the thread left the keyboard up")
    }
}
