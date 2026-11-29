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

    private func openDrawer() {
        let menu = app.buttons["Open sidebar"]
        need(menu, "Open sidebar")
        menu.tap()
        settle()
    }

    private func closeDrawer() {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.96, dy: 0.5)).tap()
        settle()
    }

    /// Scrolls the page's scroll view to its end, shoots it, and scrolls back to the top.
    private func scrollToEnd(_ name: String) {
        let scroll = app.scrollViews.firstMatch
        for _ in 0..<8 { scroll.swipeUp(velocity: .fast) }
        settle()
        shot(name)
        for _ in 0..<8 { scroll.swipeDown(velocity: .fast) }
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
        chooseMode("Month")
        settle(3)
        shot("live-planner-month")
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
        let search = app.textFields["Search agents"].firstMatch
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
        let search = app.textFields["Search agents"].firstMatch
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

    /// The Agents drawer on real data (`TEST=testAgentsDrawer sim-live.sh`): it opens from the list and, by its menu button,
    /// inside a thread; an unread row switches threads (or, with nothing unread, a filter goes back to the list); and in a
    /// thread the left-edge swipe still goes back.
    func testAgentsDrawer() {
        app.launchArguments = ["-liveReadOnly"]
        launch()
        tab("Agents")
        openDrawer()
        shot("drawer-list")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Working'")).firstMatch.exists, "the drawer has no filters")
        closeDrawer()
        let card = app.buttons["agent-card"].firstMatch
        need(card, "first agent card")
        card.tap()
        need(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Message '")).firstMatch, "the thread's message bar")
        settle()
        openDrawer()
        shot("drawer-thread")
        let unread = app.buttons["drawer-unread"].firstMatch
        if unread.exists {
            unread.tap()
            settle(2)
            shot("drawer-jumped")
        } else {
            note("drawer-unread", "nothing unread on live data; All caught up shown")
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Idle'")).firstMatch.tap()
            settle(2)
            shot("drawer-filter-from-thread")
            XCTAssertTrue(app.textFields["Search agents"].exists, "a filter chosen in a thread did not go back to the list")
            app.buttons["agent-card"].firstMatch.tap()
            settle(2)
        }
        let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.5))
        edge.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)), withVelocity: 600, thenHoldForDuration: 0)
        settle()
        shot("thread-edge-swipe")
        XCTAssertTrue(app.textFields["Search agents"].exists, "the left-edge swipe in a thread did not go back to the list")
    }

    func testTour() {
        launch()
        pages(suffix: "")
    }

    func testDark() {
        XCUIDevice.shared.appearance = .dark
        defer { XCUIDevice.shared.appearance = .light }
        launch()
        pages(suffix: "-dark")
    }

    private func chooseMode(_ mode: String, shotMenu: Bool = false) {
        let chip = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Planner view'")).firstMatch
        need(chip, "Planner view chip")
        chip.tap()
        settle()
        if shotMenu { shot("planner-mode-menu") }
        let item = app.buttons[mode].firstMatch
        need(item, "\(mode) menu item")
        item.tap()
    }

    private func pages(suffix: String) {
        let dark = !suffix.isEmpty
        tab("Agents")
        shot("agents-list\(suffix)")
        if !dark {
            let talk = app.buttons["Talk to Dadi"].firstMatch
            need(talk, "Talk to Dadi bar", timeout: 5)
            talk.tap()
            settle(1)
            shot("agents-keyboard")
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)).tap()
            settle()
        }
        if !dark {
            let card = app.buttons["agent-card"].firstMatch
            need(card, "first agent card")
            card.tap()
            for frame in 1...5 { shot("thread-push-\(frame)") }
            settle(3)
            shot("thread-open")
            for _ in 0..<2 { app.scrollViews.firstMatch.swipeDown(velocity: .fast) }
            settle()
            shot("thread-open-scrolled-up")
            for _ in 0..<2 { app.scrollViews.firstMatch.swipeUp(velocity: .slow) }
            settle()
            shot("thread-open-scrolled-down")
            scrollToEnd("thread-open-end")
            let held = app.scrollViews.firstMatch.staticTexts.allElementsBoundByIndex.first { $0.isHittable && $0.frame.minY > 250 && $0.frame.maxY < 600 }
            need(held ?? app.staticTexts.firstMatch, "a message in the middle of the thread", timeout: 5)
            held?.press(forDuration: 1.2)
            settle()
            shot("thread-hold-menu")
            let reply = app.buttons["Reply"].firstMatch
            need(reply, "Reply in the held message's menu", timeout: 5)
            reply.tap()
            settle()
            shot("thread-quote")
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)).tap()
            settle()
            let bar = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Message '")).firstMatch
            need(bar, "the thread's message bar in the dock", timeout: 5)
            bar.tap()
            settle(1)
            shot("thread-keyboard")
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)).tap()
            settle()
            app.scrollViews.firstMatch.swipeRight()
            settle()
            shot("thread-swipe-message")
            let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.01, dy: 0.5))
            edge.press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)))
            settle()
            shot("thread-edge-swipe")
            tab("Agents")
            settle()
        }
        if !dark { scrollToEnd("agents-list-end") }
        openDrawer()
        shot("agents-drawer\(suffix)")
        closeDrawer()

        tab("Planner")
        shot("planner-day\(suffix)")
        if !dark { scrollToEnd("planner-day-end") }
        openDrawer()
        shot("planner-drawer\(suffix)")
        closeDrawer()
        chooseMode("Month", shotMenu: !dark)
        settle(2)
        shot("planner-month\(suffix)")
        let bare = app.buttons.matching(NSPredicate(format: "label MATCHES '^[A-Za-z]+day, [A-Za-z]+ [0-9]+$'")).allElementsBoundByIndex.first { $0.isHittable }
        guard let bare else { return XCTFail("no hittable month day") }
        bare.tap()
        settle()
        shot("planner-month-empty\(suffix)")
        XCUIDevice.shared.orientation = .landscapeLeft
        settle(3)
        shot("planner-landscape\(suffix)")
        XCUIDevice.shared.orientation = .portrait
        settle(3)
        let openDay = app.buttons["Open day"].firstMatch
        need(openDay, "Open day")
        openDay.tap()
        settle(2)
        shot("planner-day-empty\(suffix)")
        openDrawer()
        let checklist = app.buttons["Checklist"].firstMatch
        need(checklist, "Checklist row")
        checklist.tap()
        settle(2)
        shot("planner-checklist\(suffix)")
        openDrawer()
        let timeline = app.buttons["Timeline"].firstMatch
        need(timeline, "Timeline row")
        timeline.tap()
        settle()
        chooseMode("Day")
        settle()

        tab("Ghar")
        shot("ghar\(suffix)")
        if !dark {
            XCUIDevice.shared.orientation = .landscapeLeft
            settle(2)
            shot("ghar-landscape")
            XCUIDevice.shared.orientation = .portrait
            settle(2)
        }
        tab("Chaavi")
        shot("chaavi\(suffix)")
        tab("System")
        shot("system\(suffix)")
        app.swipeUp()
        settle()
        shot("system-lower\(suffix)")
    }
}
