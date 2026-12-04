import XCTest

/// The native shell on real data, read-only (`TEST=testNative sim-live.sh`, `testNativeDark`, `testNativeLandscape`): every
/// tab's navigation bar, its menus and search, the system context menu on a card and on a long agent message, a thread and
/// the agent sheet. A shot per screen; a missing bar control fails.
@MainActor
final class NativeTour: XCTestCase {
    private var app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-liveReadOnly"]
    }

    override func tearDown() {
        XCUIDevice.shared.appearance = .light
        XCUIDevice.shared.orientation = .portrait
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

    private func settle(_ seconds: TimeInterval = 1.5) { Thread.sleep(forTimeInterval: seconds) }

    private func tab(_ name: String) {
        let item = app.tabBars.buttons[name].firstMatch
        if !item.waitForExistence(timeout: 2) {
            app.tabBars.buttons.firstMatch.tap()
            settle(1)
        }
        need(item, "tab \(name)")
        item.tap()
        settle(2)
    }

    /// Taps the bar button labelled `label`, shoots what it opens, and puts it away.
    private func openMenu(_ label: String, shot name: String) {
        let button = app.windows.firstMatch.buttons[label].firstMatch
        need(button, label)
        press(button)
        settle(1)
        shot(name)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)).tap()
        settle(1)
    }

    /// Dismisses an open context menu.
    private func dismissMenu() {
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.06)).tap()
        settle(1)
    }

    private func launch() {
        app.launch()
        if !app.tabBars.firstMatch.waitForExistence(timeout: 60) {
            shot("connecting-stuck")
            XCTFail("tab bar never appeared within 60 s")
        }
        settle(3)
    }

    /// The first agent row in the app's main window. Once a context menu has been shown UIKit keeps its container window, with
    /// a copy of the row it lifted, and an app-wide query finds that copy first.
    private var agentRow: XCUIElement {
        app.windows.firstMatch.buttons.matching(identifier: "agent-card").firstMatch
    }

    /// Taps the middle of `element` by its place on screen: XCUITest judges everything under the kept menu window unhittable.
    private func press(_ element: XCUIElement) {
        element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }

    func testNative() {
        launch()
        walk(suffix: "")
    }

    func testNativeDark() {
        XCUIDevice.shared.appearance = .dark
        launch()
        walk(suffix: "-dark")
    }

    func testNativeLandscape() {
        launch()
        XCUIDevice.shared.orientation = .landscapeLeft
        settle(3)
        for name in ["Agents", "Planner", "Ghar", "Chaavi", "System"] {
            tab(name)
            shot("land-\(name.lowercased())")
            XCTAssertTrue(app.tabBars.buttons[name].firstMatch.isSelected, "\(name) is not the selected tab in landscape")
        }
        tab("Agents")
        need(agentRow, "an agent row")
        agentRow.tap()
        settle(4)
        shot("land-agents-thread")
    }

    /// The row of the vault item named `name`, in the app's main window.
    private func vaultRow(_ name: String) -> XCUIElement {
        app.windows.firstMatch.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
    }

    /// The Chaavi page on real data, read-only (`TEST=NativeTour/testChaavi sim-live.sh`): the list and its gate, the Vault menu,
    /// search, an item with a password and a code (its smart copy opens a menu; nothing is chosen, so no secret is fetched), an
    /// item with one secret, then the row's hold menu. A copy, a reveal or an unlock would be a request, and the run must show none.
    func testChaavi() {
        launch()
        tab("Chaavi")
        shot("chaavi-live")
        openMenu("Vault", shot: "chaavi-vault-menu")
        let single = vaultRow("Apple")
        need(single, "a row with one secret")
        press(single)
        settle(3)
        shot("chaavi-sheet-single")
        app.swipeDown(velocity: .fast)
        settle(1.5)
        let search = app.buttons["Search"].firstMatch
        need(search, "the search button")
        press(search)
        settle(1)
        app.typeText("Reddit")
        settle(1.5)
        shot("chaavi-search")
        let several = vaultRow("Reddit")
        need(several, "a row with a password and a code")
        press(several)
        settle(3)
        shot("chaavi-sheet-several")
        let copy = app.buttons["Copy"].firstMatch
        need(copy, "the smart copy control")
        press(copy)
        settle(1)
        shot("chaavi-copy-menu")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)).tap()
        settle(1)
        app.swipeDown(velocity: .fast)
        settle(1.5)
        // Context menus last: once one has been shown UIKit keeps its window.
        need(vaultRow("Reddit"), "the row to hold")
        vaultRow("Reddit").press(forDuration: 1.0)
        settle(1)
        shot("chaavi-hold")
        XCTAssertTrue(app.buttons["Copy password"].waitForExistence(timeout: 3), "holding an item offered no copy action")
    }

    func testChaaviLandscape() {
        launch()
        XCUIDevice.shared.orientation = .landscapeLeft
        settle(3)
        tab("Chaavi")
        shot("chaavi-land")
        let row = vaultRow("Apple")
        need(row, "a row")
        press(row)
        settle(3)
        shot("chaavi-land-detail")
    }

    private func walk(suffix: String) {
        tab("Agents")
        shot("agents\(suffix)")
        need(agentRow, "an agent row")
        agentRow.tap()
        need(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Message ' AND elementType != %d", XCUIElement.ElementType.button.rawValue)).firstMatch, "the thread's composer")
        settle(4)
        shot("thread\(suffix)")
        let info = app.buttons["thread-header"].firstMatch
        need(info, "the thread's header")
        info.tap()
        settle(3)
        shot("agent-sheet\(suffix)")
        app.swipeDown(velocity: .fast)
        settle()
        app.navigationBars.buttons.firstMatch.tap()
        settle()
        tab("Planner")
        shot("planner\(suffix)")
        app.buttons["Go to date"].firstMatch.tap()
        settle(2)
        shot("planner-goto\(suffix)")
        app.swipeDown(velocity: .fast)
        settle()
        tab("Ghar")
        shot("ghar\(suffix)")
        openMenu("Show", shot: "ghar-menu\(suffix)")
        tab("Chaavi")
        shot("chaavi\(suffix)")
        openMenu("Vault", shot: "chaavi-menu\(suffix)")
        tab("System")
        shot("system\(suffix)")
        openMenu("Jump to section", shot: "system-menu\(suffix)")
        // Context menus last: once one has been shown UIKit keeps its window, and XCUITest's element taps miss under it.
        tab("Agents")
        let long = app.staticTexts.allElementsBoundByIndex.filter { $0.label.count > 160 && $0.isHittable }.first
        if let long {
            long.press(forDuration: 1.0)
            settle(1)
            shot("thread-hold-long\(suffix)")
            dismissMenu()
        }
        app.navigationBars.buttons.firstMatch.tap()
        settle(2)
        need(agentRow, "an agent row")
        agentRow.press(forDuration: 1.0)
        settle(1)
        shot("agents-hold\(suffix)")
        XCTAssertTrue(app.buttons["Agent details"].waitForExistence(timeout: 3), "holding an agent row offered no menu")
    }
}
