import SwiftUI
import Testing
import UIKit
@testable import Khisso

/// The visual harness: real views over stubbed `*.dadi` services (typed fixtures, or a recorded snapshot of the real services that
/// refuses every write), photographed from a window. `shoot` writes a PNG per scene for `khisso-tools/shots.sh` and runs only when that
/// script sets `KHISSO_SHOTS`; `smoke` mounts a few scenes that need no data and fails on a blank screen, and runs with every
/// `DadiTests` run, CI included.
///
/// Swift Testing, not XCTest: the harness writes its own PNGs and needs no `XCTAttachment`, so nothing here requires `XCTestCase`
/// (the smoke images are attached with Swift Testing's `Attachment`). A scene waits with `Task.sleep`, not by spinning the run loop:
/// a main-actor test body runs inside a main-queue job, so a nested run loop would starve the very tasks the scene is loading with.
@MainActor
@Suite(.serialized) struct PreviewHarness {
    func session() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        #if DEBUG && targetEnvironment(simulator)
        if let folder = (try? String(contentsOfFile: "\(shotsDir)/../snapshot.txt", encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines), !folder.isEmpty {
            LiveReadOnly.snapshot = URL(fileURLWithPath: folder, isDirectory: true)
            config.protocolClasses = [GuardProtocol.self]
        }
        #endif
        return URLSession(configuration: config)
    }

    /// Photographs each of `scenes` (only those named in `KHISSO_SCENES`, else in `scenes.txt`, when either is not empty) and returns
    /// each scene's image.
    @discardableResult
    func shoot(_ scenes: [Scene], wait: TimeInterval = 14, only chosen: Set<String>? = nil, writing: Bool = true) async throws -> [String: UIImage] {
        let found = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.windows.first }.first
        let window = try #require(found)
        var taken: [String: UIImage] = [:]
        let only = (ProcessInfo.processInfo.environment["KHISSO_SCENES"] ?? (try? String(contentsOfFile: "\(shotsDir)/../scenes.txt", encoding: .utf8))).flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : Set($0.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ",").map(String.init)) }
        let homeZone = NSTimeZone.default
        for scene in scenes where chosen?.contains(scene.name) ?? only?.contains(scene.name) ?? true {
            NSTimeZone.default = homeZone
            try? FileManager.default.removeItem(atPath: "\(shotsDir)/../roster.txt")
            HarnessState.hathOverride = nil
            try await Self.turn(toLandscape: scene.landscape)
            window.rootViewController = UIHostingController(rootView: AnyView(scene.view.environment(\.scenePhase, .active)))
            window.makeKeyAndVisible()
            try await Task.sleep(for: .seconds(scene.wait ?? wait))
            let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
                window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            }
            taken[scene.name] = image
            if writing { try image.pngData()!.write(to: URL(fileURLWithPath: "\(shotsDir)/\(scene.name).png")) }
            for step in scene.steps where writing {
                if let act = step.act { act(window) }
                let pressed = step.typing.map { Drive.type($0, window: window) } ?? (step.tap.isEmpty ? true : Drive.tap(step.tap, text: step.text, window: window))
                let line = "STEP \(scene.name) \(step.tap) -> \(pressed ? "pressed" : "NOT FOUND")\n"
                if let handle = FileHandle(forWritingAtPath: "\(shotsDir)/requests.log") { handle.seekToEndOfFile(); handle.write(Data(line.utf8)); handle.closeFile() }
                try await Task.sleep(for: .seconds(step.wait))
                let after = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) }
                try after.pngData()!.write(to: URL(fileURLWithPath: "\(shotsDir)/\(step.shot).png"))
            }
        }
        try await Self.turn(toLandscape: false)
        return taken
    }

    /// Turns the window's scene to landscape or back to portrait, as a person turns the phone, and waits for it to settle.
    private static func turn(toLandscape landscape: Bool) async throws {
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        let want: UIInterfaceOrientation = landscape ? .landscapeLeft : .portrait
        guard scene.effectiveGeometry.interfaceOrientation != want else { return }
        AppOrientation.allow(landscape ? .landscape : .portrait)
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: landscape ? .landscapeLeft : .portrait))
        try await Task.sleep(for: .seconds(2))
    }

    /// Every scene, as PNGs in `shotsDir`.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["KHISSO_SHOTS"] != nil, "set by khisso-tools/shots.sh"))
    func shootEveryScene() async throws {
        let services = Services(session: session())
        try await shoot(Scenes.all(services))
    }

    /// The scenes that need no fixture data render something other than a blank field.
    @Test func smokeScenesRender() async throws {
        let services = Services(session: session())
        let images = try await shoot(Scenes.all(services), wait: 1.5, only: Self.smokeScenes, writing: false)
        #expect(Set(images.keys) == Self.smokeScenes)
        for (name, image) in images {
            #expect(Self.hasContent(image), "\(name) rendered a blank screen")
            if let png = image.pngData() { Attachment.record(png, named: "\(name).png") }
        }
    }

    /// Scenes built from views and local values alone: no service answers them.
    static let smokeScenes: Set<String> = ["states", "links", "composerForms", "agentTiles"]

    /// True when the image holds more than one color, which a screen that failed to draw does not.
    private static func hasContent(_ image: UIImage) -> Bool {
        guard let cg = image.cgImage, let data = cg.dataProvider?.data, let bytes = CFDataGetBytePtr(data) else { return false }
        let length = CFDataGetLength(data)
        let first = (bytes[0], bytes[1], bytes[2])
        return stride(from: 0, to: length - 3, by: 4 * 97).contains { (bytes[$0], bytes[$0 + 1], bytes[$0 + 2]) != first }
    }
}
