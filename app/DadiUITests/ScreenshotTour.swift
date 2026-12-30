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

    /// The Agents search field; the search is a toolbar button until it is tapped, so it opens first.
    private func openSearch() -> XCUIElement {
        let field = app.searchFields["Search agents"].firstMatch
        if !field.exists {
            // by place: a context menu shown earlier keeps its window, under which element taps miss
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.097)).tap()
            settle(1)
        }
        return app.searchFields.firstMatch
    }

    private func settle(_ seconds: TimeInterval = 1.5) { Thread.sleep(forTimeInterval: seconds) }

    /// The open thread's composer: its field, which takes the keyboard when tapped.
    private var messageBar: XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Message '")).firstMatch
    }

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
        let mark = app.buttons["connecting-wordmark"]
        need(mark, "connecting wordmark", timeout: 10)
        shot("connecting")
        XCTAssertFalse(app.buttons["connecting-power"].isHittable, "power shows only once an attempt failed")
        app.terminate()
        app.launchArguments = ["-holdConnecting", "-holdFailed"]
        app.launch()
        let forget = app.buttons["connecting-forget"]
        need(forget, "Forget this device button", timeout: 15)
        let shown = expectation(for: NSPredicate(format: "isHittable == true"), evaluatedWith: app.buttons["connecting-power"])
        wait(for: [shown], timeout: 10)
        settle(1)
        shot("connecting-failed")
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
        need(messageBar, "the thread's composer")
        settle(10)
        shot("live-thread")
        XCTAssertGreaterThan(app.scrollViews["thread-messages"].staticTexts.count, 0, "the opened thread laid out no messages")
        app.scrollViews.firstMatch.swipeDown(velocity: .fast)
        settle(2)
        shot("live-thread-up")
        app.navigationBars.buttons.firstMatch.tap()
        settle(1)
        app.swipeUp()
        settle()
        shot("live-agents-lower")
        app.swipeDown()
        settle()
        tab("Planner")
        settle(3)
        shot("live-planner-day")
        tab("Ghar")
        settle(2)
        shot("live-ghar")
        // Chaavi is never shot over the live vault (fixtures only).
        tab("System")
        settle(4)
        shot("live-system")
        app.swipeUp()
        settle()
        shot("live-system-lower")
        app.swipeUp()
        settle()
        shot("live-system-lowest")
    }

    /// The file popover over the real box, read-only: opens the Markdown file LIVE_FILE names (a `file://` link, whose
    /// relative picture is read through Nas) and then searches its folder by name. The app notes how long each took in
    /// its request log (NOTE lines). Run through `sim-live.sh` with `TEST_RUNNER_LIVE_FILE` set.
    func testLiveFiles() {
        guard let file = ProcessInfo.processInfo.environment["LIVE_FILE"], let cut = file.lastIndex(of: "/") else { return XCTFail("LIVE_FILE is not set") }
        for (pass, link) in [file, String(file[...cut])].enumerated() {
            app.terminate()
            app.launchArguments = ["-liveReadOnly", "-landingLog", "-openFile", link]
            launch()
            tab("Agents")
            let card = app.buttons.matching(NSPredicate(format: "identifier IN {'agent-card', 'agent-tile'}")).firstMatch
            need(card, "an agent card")
            card.tap()
            settle(pass == 0 ? 14 : 6)
            if pass == 1 {
                let field = app.searchFields.firstMatch
                need(field, "the folder's search field")
                field.tap()
                field.typeText("notes")
                settle(6)
            }
            shot("live-files-\(pass)")
        }
    }

    /// Where threads land, on real data (`TEST=testLandings sim-live.sh`): opens the first eight agents' threads, each
    /// twice (from the network, then from what is held), flicks up and back in each, and leaves the frame-by-frame record
    /// in the app's `tmp/landing.log` (LandingLog). `LANDINGS` in the environment names how many agents.
    func testLandings() {
        app.launchArguments = ["-liveReadOnly", "-landingLog"]
        launch()
        tab("Agents")
        let named = (ProcessInfo.processInfo.environment["LANDING_THREADS"] ?? "").split(separator: ",").map(String.init)
        let rows = app.buttons.matching(NSPredicate(format: "identifier IN {'agent-card', 'agent-tile'}"))
        let count = named.isEmpty ? min(8, rows.count) : named.count
        for index in 0..<count {
            for pass in 0..<2 {
                let card = named.isEmpty ? rows.element(boundBy: index) : rows.matching(NSPredicate(format: "label BEGINSWITH %@", named[index])).firstMatch
                need(card, "agent card \(index)")
                // The dock covers the foot of the list: bring the card above it before the tap.
                for _ in 0..<8 where card.frame.midY > app.frame.height - 300 {
                    app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)))
                    settle(0.8)
                }
                card.tap()
                need(messageBar, "the thread's composer")
                settle(pass == 0 ? 6 : 3)
                shot("landing-\(index)-\(pass)")
                if pass == 1 {
                    app.scrollViews["thread-messages"].firstMatch.swipeDown(velocity: .fast)
                    settle(2)
                    app.scrollViews["thread-messages"].firstMatch.swipeUp(velocity: .fast)
                    settle(2)
                }
                app.navigationBars.buttons["BackButton"].firstMatch.tap()
                settle(1.5)
                if messageBar.exists {
                    shot("BACK-DID-NOTHING-\(index)-\(pass)")
                    app.navigationBars.buttons["BackButton"].firstMatch.tap()
                    settle(1.5)
                }
            }
        }
    }

    /// The System page alone on real data (`TEST=testLiveSystem sim-live.sh`): its top, then each screen below.
    func testLiveSystem() {
        app.launchArguments = ["-liveReadOnly"]
        launch()
        tab("System")
        settle(5)
        shot("live-system")
        for index in 1...3 {
            app.swipeUp()
            settle()
            shot("live-system-\(index)")
        }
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
        let search = openSearch()
        need(search, "Search agents")
        search.tap()
        settle(1)
        XCTAssertTrue(app.keyboards.firstMatch.exists, "tapping Search agents brought up no keyboard")
        shot("agents-search-keyboard")
    }

    /// The Agents surface on real data (`TEST=testAgents sim-live.sh`): search opens and holding a tile offers its menu. Each step leaves a shot; a missing menu fails.
    func testAgents() {
        app.launchArguments = ["-liveReadOnly"]
        launch()
        tab("Agents")
        shot("agents-list")
        let search = openSearch()
        need(search, "Search agents")
        search.tap()
        settle(1)
        note("search-focus", "keyboard after tapping search: \(app.keyboards.firstMatch.exists)")
        shot("agents-search-tapped")
        if app.buttons["Cancel"].firstMatch.exists { app.buttons["Close"].firstMatch.tap() }
        settle()
        let tile = app.windows.firstMatch.buttons["agent-tile"].firstMatch
        if tile.waitForExistence(timeout: 3) {
            tile.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)).press(forDuration: 1.2)
            settle(1.5)
            shot("agents-tile-hold")
            XCTAssertTrue(app.buttons["Agent Details"].waitForExistence(timeout: 3), "holding a tile offered no hold menu")
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.06)).tap()
            settle()
        }
    }

    /// Holding an agent row offers its menu (`TEST=testAgentsRow sim-live.sh`); a fresh launch, since a menu shown earlier keeps its window.
    func testAgentsRow() {
        app.launchArguments = ["-liveReadOnly"]
        launch()
        tab("Agents")
        let card = app.buttons["agent-card"].firstMatch
        need(card, "first agent card")
        card.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 1.2)
        settle(1)
        shot("agents-hold")
        XCTAssertTrue(app.buttons["Agent details"].waitForExistence(timeout: 3), "holding an agent card offered no menu")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.06)).tap()
        settle()
    }

    /// The long thread opens from its tile or row on real data (`TEST=testAgentsThread sim-live.sh`), a message's hold offers Reply,
    /// and the composer survives its plus and closes cleanly. A context menu shown earlier keeps its window and swallows taps, so
    /// this walk starts fresh and shows no menu before the thread opens.
    func testAgentsThread() {
        app.launchArguments = ["-liveReadOnly"]
        launch()
        tab("Agents")
        let long = app.buttons.matching(NSPredicate(format: "(identifier == 'agent-card' OR identifier == 'agent-tile') AND label BEGINSWITH 'films-project-manager'")).firstMatch
        need(long, "the films agent card")
        long.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        for frame in 1...4 { shot("thread-open-\(frame)") }
        let bar = messageBar
        need(bar, "the thread's composer")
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
        let plus = app.buttons["Add"].firstMatch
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
