import XCTest

/// Bench is the phone's remote control: one UI test that reads a short command script from the environment variable
/// `BENCH_SCRIPT` (passed as `TEST_RUNNER_BENCH_SCRIPT` to `xcodebuild test-without-building`, so a new script needs no
/// rebuild) and runs it step by step, one command per line, against the installed app. `khisso-tools/bench.sh` drives it
/// and exports the shots. It is read-only by default: a tap or hold on anything that would write (send, delete, stop, a
/// switch, a light) is refused unless the line starts with `allowWrite` and `BENCH_ALLOW_WRITE=1` is set. The README's
/// Tooling section lists the commands.
@MainActor
final class Bench: XCTestCase {
    private let app = XCUIApplication()

    /// Labels and identifiers a read-only run never taps or holds: they send, change or delete something.
    private static let writes = ["send", "delete", "stop", "pause", "resume", "mark read", "all off", "evening", "save", "create",
                                 "rename", "remove", "stop repeating", "cancel reminder", "light-pebble", "attended", "going", "lock now"]

    /// Runs `BENCH_SCRIPT`, failing at the first step that cannot be done.
    func testScript() {
        do { try runScript() } catch { XCTFail("\(error)") }
    }

    private func runScript() throws {
        continueAfterFailure = false
        let environment = ProcessInfo.processInfo.environment
        let script = try XCTUnwrap(environment["BENCH_SCRIPT"], "set TEST_RUNNER_BENCH_SCRIPT")
        let writesAllowed = environment["BENCH_ALLOW_WRITE"] == "1"
        let lines = script.replacingOccurrences(of: "\\n", with: "\n").split(whereSeparator: { $0.isNewline || $0 == ";" })
        var ran = 0
        for (index, raw) in lines.enumerated() {
            var line = raw.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty, !line.hasPrefix("#") else { continue }
            var allowWrite = false
            if line.hasPrefix("allowWrite ") {
                allowWrite = writesAllowed
                line.removeFirst("allowWrite ".count)
            }
            let parts = line.split(separator: " ", maxSplits: 1).map(String.init)
            let command = parts[0], argument = parts.count > 1 ? parts[1] : ""
            try XCTContext.runActivity(named: "\(index + 1): \(line)") { _ in
                try run(command, argument, allowWrite: allowWrite)
            }
            ran += 1
        }
        XCTAssertGreaterThan(ran, 0, "the script had no steps: \(script.prefix(200))")
    }

    private func run(_ command: String, _ argument: String, allowWrite: Bool) throws {
        switch command {
        case "launch":
            app.launchArguments = argument.split(separator: " ").map(String.init)
            app.launch()
        case "tab":
            try hittable(app.tabBars.buttons[argument], argument).tap()
        case "tap":
            try guardRead(argument, allowWrite)
            try hittable(element(argument), argument).tap()
        case "hold":
            let (target, seconds) = split(argument, default: 1.2)
            try guardRead(target, allowWrite)
            try hittable(element(target), target).press(forDuration: seconds)
        case "swipe":
            let (direction, target) = (argument.split(separator: " ").first.map(String.init) ?? "up", argument.split(separator: " ").dropFirst().joined(separator: " "))
            let on = target.isEmpty ? app.windows.firstMatch : element(target)
            switch direction {
            case "down": on.swipeDown()
            case "left": on.swipeLeft()
            case "right": on.swipeRight()
            default: on.swipeUp()
            }
        case "pinch":
            let (target, scale) = split(argument, default: 2)
            element(target).pinch(withScale: scale, velocity: scale > 1 ? 1 : -1)
        case "type":
            let field = [app.searchFields.firstMatch, app.textFields.firstMatch, app.textViews.firstMatch].first { $0.exists && $0.hasFocus }
            if let field { field.typeText(argument) } else { app.typeText(argument) }
        case "wait":
            let (target, seconds) = split(argument, default: 10)
            XCTAssertTrue(element(target).waitForExistence(timeout: seconds), "\(target) did not appear")
        case "exists":
            XCTAssertTrue(element(argument).waitForExistence(timeout: 5), "\(argument) does not exist")
        case "absent":
            XCTAssertFalse(element(argument).exists, "\(argument) exists")
        case "scrollto":
            var tries = 0
            while !element(argument).isHittable && tries < 10 { app.windows.firstMatch.swipeUp(); tries += 1 }
            XCTAssertTrue(element(argument).isHittable, "\(argument) not reached")
        case "back":
            app.navigationBars.buttons.firstMatch.tap()
        case "sleep":
            Thread.sleep(forTimeInterval: Double(argument) ?? 1)
        case "tree":
            let tree = XCTAttachment(string: app.debugDescription)
            tree.name = argument.isEmpty ? "tree" : argument
            tree.lifetime = .keepAlways
            add(tree)
        case "shot":
            let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            shot.name = argument.isEmpty ? "bench" : argument
            shot.lifetime = .keepAlways
            add(shot)
        default:
            XCTFail("unknown bench command: \(command)")
        }
    }

    /// An element by accessibility identifier or label, anywhere in the app; a key ending in `…` matches the start of a label
    /// (a label that changes, such as a running row's elapsed time).
    private func element(_ key: String) -> XCUIElement {
        if key.hasSuffix("…") {
            return app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", String(key.dropLast()))).firstMatch
        }
        let byId = app.descendants(matching: .any).matching(identifier: key).firstMatch
        return byId.exists ? byId : app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", key)).firstMatch
    }

    /// The element once it can be touched, failing after ten seconds.
    private func hittable(_ element: XCUIElement, _ key: String) throws -> XCUIElement {
        XCTAssertTrue(element.waitForExistence(timeout: 10), "\(key) not found")
        if element.elementType == .switch || element.elementType == .slider { throw BenchRefusal(key: key) }
        return element
    }

    /// Refuses a touch on something that writes, unless the line was allowed to.
    private func guardRead(_ key: String, _ allowWrite: Bool) throws {
        let lowered = key.lowercased()
        if !allowWrite, Self.writes.contains(where: { lowered.contains($0) }) { throw BenchRefusal(key: key) }
    }

    /// A `target seconds` argument split into its parts.
    private func split(_ argument: String, default value: Double) -> (String, Double) {
        let words = argument.split(separator: " ").map(String.init)
        if let last = words.last, let number = Double(last), words.count > 1 { return (words.dropLast().joined(separator: " "), number) }
        return (argument, value)
    }
}

/// A bench step refused because it would change real data.
struct BenchRefusal: Error, CustomStringConvertible {
    let key: String
    var description: String { "refused: \(key) would write; mark the line allowWrite and set BENCH_ALLOW_WRITE=1 only with Ankur's approval" }
}
