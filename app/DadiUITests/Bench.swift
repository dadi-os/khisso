import XCTest
import notify

/// Bench is the phone's remote control: one UI test that reads a short command script from the environment variable
/// `BENCH_SCRIPT` (passed as `TEST_RUNNER_BENCH_SCRIPT` to `xcodebuild test-without-building`, so a new script needs no
/// rebuild) and runs it step by step, one command per line, against the installed app. `khisso-tools/bench.sh` drives it
/// and exports the shots. It is read-only by default: a tap or hold on anything that would write (send, delete, stop, a
/// switch, a light) is refused unless the line starts with `allowWrite` and `BENCH_ALLOW_WRITE=1` is set. The README's
/// Tooling section lists the commands.
@MainActor
final class Bench: XCTestCase {
    private var app = XCUIApplication()
    /// The bursts still shooting, which the script waits for before it ends.
    private var bursts: [Burst] = []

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
        for burst in bursts {
            while !burst.finished { RunLoop.current.run(until: Date().addingTimeInterval(0.1)) }
            for (at, data) in burst.frames {
                let shot = XCTAttachment(data: data, uniformTypeIdentifier: "public.jpeg")
                shot.name = String(format: "%@-%05d", burst.name, at)
                shot.lifetime = .keepAlways
                add(shot)
            }
        }
        XCTAssertGreaterThan(ran, 0, "the script had no steps: \(script.prefix(200))")
    }

    private func run(_ command: String, _ argument: String, allowWrite: Bool) throws {
        switch command {
        case "launch":
            app.launchArguments = argument.split(separator: " ").map(String.init)
            // The fixture shell lives in the test bundle, which needs the test frameworks: the developer disk image's on a
            // phone, the ones this runner was itself started with on a simulator.
            #if targetEnvironment(simulator)
            let frameworks = ProcessInfo.processInfo.environment.filter { ["DYLD_FRAMEWORK_PATH", "DYLD_LIBRARY_PATH"].contains($0.key) }
            #else
            let frameworks = ["DYLD_FRAMEWORK_PATH": "/System/Developer/Library/Frameworks", "DYLD_LIBRARY_PATH": "/System/Developer/usr/lib"]
            #endif
            app.launchEnvironment = app.launchArguments.contains("-fixture") ? frameworks : [:]
            app.launch()
        case "app":
            // app <bundle id>: launches another app and aims the next steps at it (a system screen measured for reference).
            app = XCUIApplication(bundleIdentifier: argument)
            app.launch()
        case "tab":
            try hittable(app.tabBars.buttons[argument], argument).tap()
        case "tap":
            try guardRead(argument, allowWrite)
            try hittable(element(argument), argument).tap()
        case "touch":
            // touch <fx> <fy> [dx dy [speed pt/s [hold s]]]: a tap at a point of the window (fractions of its width and height), or a
            // finger-speed drag from it.
            let at = argument.split(separator: " ").compactMap { Double($0) }
            guard at.count == 2 || at.count >= 4 else { return XCTFail("touch <fx> <fy> [dx dy [speed [hold]]]") }
            let point = app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: at[0], dy: at[1]))
            if at.count == 2 { point.tap() } else {
                point.press(forDuration: 0.05, thenDragTo: point.withOffset(CGVector(dx: at[2], dy: at[3])), withVelocity: XCUIGestureVelocity(at.count > 4 ? at[4] : 200), thenHoldForDuration: at.count > 5 ? at[5] : 0)
            }
        case "press":
            // press <fx> <fy> [seconds]: a finger held still at a point of the window.
            let at = argument.split(separator: " ").compactMap { Double($0) }
            guard at.count >= 2 else { return XCTFail("press <fx> <fy> [seconds]") }
            app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: at[0], dy: at[1])).press(forDuration: at.count > 2 ? at[2] : 1)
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
        case "drag":
            // drag <target> <dx> <dy> [speed pt/s] [hold s] [press s]: a finger-speed drag from the target's centre, held at its end;
            // a press of a second first is the hold that lifts a row before it moves.
            let words = argument.split(separator: " ").map(String.init)
            let numbers = words.reversed().prefix { Double($0) != nil }.reversed().compactMap(Double.init)
            guard numbers.count >= 2 else { return XCTFail("drag <target> <dx> <dy> [speed] [hold] [press]") }
            let target = words.dropLast(numbers.count).joined(separator: " ")
            try guardRead(target, allowWrite)
            let on = target.isEmpty ? app.windows.firstMatch : try hittable(element(target), target)
            let start = on.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            let end = start.withOffset(CGVector(dx: numbers[0], dy: numbers[1]))
            start.press(forDuration: numbers.count > 4 ? numbers[4] : 0.05, thenDragTo: end, withVelocity: XCUIGestureVelocity(numbers.count > 2 ? numbers[2] : 200), thenHoldForDuration: numbers.count > 3 ? numbers[3] : 0)
        case "shake":
            // The Simulator's own Shake, which UIKit answers with the undo alert.
            notify_post("com.apple.UIKit.SimulatorShake")
        case "burst":
            // burst <name> <count> [from to]: shots as fast as they come while the next steps run, cut to the band of the
            // screen between the fractions `from` and `to` of its height (the foot by default), so a page's content stays out.
            let words = argument.split(separator: " ").map(String.init)
            let name = words.first ?? "burst", count = words.count > 1 ? Int(words[1]) ?? 12 : 12
            let band = (words.count > 3 ? Double(words[2]) ?? 0.5 : 0.5, words.count > 3 ? Double(words[3]) ?? 1 : 1)
            let burst = Burst(name: name)
            bursts.append(burst)
            Thread.detachNewThread {
                let began = Date()
                for _ in 0..<count {
                    let at = Int(Date().timeIntervalSince(began) * 1000)
                    guard let image = XCUIScreen.main.screenshot().image.cgImage else { continue }
                    let rect = CGRect(x: 0, y: Double(image.height) * band.0, width: Double(image.width), height: Double(image.height) * (band.1 - band.0))
                    guard let cut = image.cropping(to: rect), let data = UIImage(cgImage: cut).jpegData(compressionQuality: 0.6) else { continue }
                    burst.add(at, data)
                }
                burst.finish()
            }
        case "pinch":
            let (target, scale) = split(argument, default: 2)
            element(target).pinch(withScale: scale, velocity: scale > 1 ? 1 : -1)
        case "type":
            let field = [app.searchFields.firstMatch, app.textFields.firstMatch, app.textViews.firstMatch].first { $0.exists && $0.hasFocus }
            let keys = argument.replacingOccurrences(of: "\\b", with: XCUIKeyboardKey.delete.rawValue).replacingOccurrences(of: "\\n", with: "\n")
            if let field { field.typeText(keys) } else { app.typeText(keys) }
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
        case "rotate":
            XCUIDevice.shared.orientation = argument == "landscape" ? .landscapeLeft : .portrait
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
    var description: String { "refused: \(key) would write; mark the line allowWrite and set BENCH_ALLOW_WRITE=1 only with the owner's approval" }
}

/// The frames one `burst` has shot, each with its time in milliseconds since the burst began, filled from its own thread.
final class Burst: @unchecked Sendable {
    let name: String
    private let lock = NSLock()
    private var shot: [(Int, Data)] = []
    private var done = false

    init(name: String) { self.name = name }

    var frames: [(Int, Data)] { lock.withLock { shot } }
    var finished: Bool { lock.withLock { done } }
    func add(_ at: Int, _ data: Data) { lock.withLock { shot.append((at, data)) } }
    func finish() { lock.withLock { done = true } }
}
