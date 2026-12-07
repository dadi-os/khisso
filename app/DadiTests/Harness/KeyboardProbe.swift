import SwiftUI
import Testing
import UIKit
@testable import Khisso

/// KeyboardProbe measures, on a real phone, how the composer follows the software keyboard: it mounts the phone shell over
/// the stubbed services (never the real box), takes and gives up the keyboard, and on every display frame writes where the
/// keyboard, the composer's glass and its words are drawn (their presentation layers, in the window). It runs only when
/// `KHISSO_PROBE` names the runs (`thread`, `home`, `threadLandscape`, `homeLandscape`), and writes one CSV per run beside
/// the harness's shots.
@MainActor
@Suite(.serialized) struct KeyboardProbe {
    @Test(.enabled(if: ProcessInfo.processInfo.environment["KHISSO_PROBE"] != nil, "set by keyboard-regression/probe.sh"))
    func composerFollowsTheKeyboard() async throws {
        let runs = (ProcessInfo.processInfo.environment["KHISSO_PROBE"] ?? "").split(separator: ",").map(String.init).filter { $0 != "ladder" }
        let services = Services(session: PreviewHarness().session())
        let found = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.windows.first }.first
        let window = try #require(found)
        let out = "\(shotsDir)/../probe"
        try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
        for run in runs {
            let landscape = run.hasSuffix("Landscape")
            try await Self.turn(toLandscape: landscape)
            let page: HomeView.Page = run.hasPrefix("thread") ? .thread("cse-431-specialist") : .dadi
            window.rootViewController = UIHostingController(rootView: AnyView(ShellHost(services: services, page: page).environment(\.scenePhase, .active)))
            window.makeKeyAndVisible()
            try await Task.sleep(for: .seconds(7))
            let sampler = Sampler(window: window)
            sampler.start()
            NSLog("KBPROBE READY \(run)")
            try await Task.sleep(for: .seconds(3))
            var notes: [String] = []
            guard let field = Self.field(in: window) else {
                try "no field".write(toFile: "\(out)/\(run).txt", atomically: true, encoding: .utf8)
                continue
            }
            if ProcessInfo.processInfo.environment["KHISSO_PROBE_HOLD"] != nil {
                // The keyboard held up in each standing state, for a screenshot of the real screen from the Mac at each
                // HOLD line, and the drawn numbers beside it.
                let words = "Can you check the quiz date again before Thursday and tell me which chapters it covers, with the room and the time, and whether the review session on Wednesday is still on, because I would like to plan the week around it"
                func hold(_ name: String) async throws {
                    try await Task.sleep(for: .seconds(1.5))
                    notes.append("\(name): \(sampler.last)")
                    NSLog("KBPROBE HOLD \(run)-\(name)")
                    try await Task.sleep(for: .seconds(5))
                    NSLog("KBPROBE RELEASE")
                    try await Task.sleep(for: .seconds(0.5))
                }
                field.becomeFirstResponder()
                try await hold("empty")
                field.insertText("Quiz")
                try await hold("one")
                field.insertText(String(words.dropFirst(4)))
                try await hold("five")
                field.autocorrectionType = .no
                field.spellCheckingType = .no
                field.inlinePredictionType = .no
                field.reloadInputViews()
                try await hold("five-plain")
                field.selectAll(nil)
                field.insertText("Quiz")
                try await hold("one-plain")
                field.resignFirstResponder()
                try await hold("down")
                sampler.stop()
                try notes.joined(separator: "\n").write(toFile: "\(out)/\(run).txt", atomically: true, encoding: .utf8)
                continue
            }
            if ProcessInfo.processInfo.environment["KHISSO_PROBE_CYCLE"] != nil {
                // Up and down over and over, for screenshots of the real screen taken from the Mac meanwhile.
                field.becomeFirstResponder()
                try await Task.sleep(for: .seconds(1))
                field.insertText("Can you check the quiz date again before Thursday and tell me which chapters it covers, with the room")
                for _ in 0..<22 {
                    field.resignFirstResponder()
                    try await Task.sleep(for: .milliseconds(650))
                    field.becomeFirstResponder()
                    try await Task.sleep(for: .milliseconds(650))
                }
                try await Task.sleep(for: .seconds(4))
                field.resignFirstResponder()
                sampler.stop()
                continue
            }
            // Empty field: up, down.
            sampler.phase = "show-empty"
            field.becomeFirstResponder()
            try await Task.sleep(for: .seconds(1.6))
            notes.append(Self.dump(window: window))
            sampler.phase = "hide-empty"
            field.resignFirstResponder()
            try await Task.sleep(for: .seconds(1.6))
            // With three lines of words: up, typed, down.
            sampler.phase = "show-again"
            field.becomeFirstResponder()
            try await Task.sleep(for: .seconds(1.4))
            sampler.phase = "typing"
            for word in "Can you check the quiz date again before Thursday and tell me which chapters it covers, with the room".split(separator: " ") {
                field.insertText(word + " ")
                try await Task.sleep(for: .milliseconds(60))
            }
            try await Task.sleep(for: .seconds(1))
            sampler.phase = "hide-words"
            field.resignFirstResponder()
            try await Task.sleep(for: .seconds(1.6))
            sampler.phase = "show-words"
            field.becomeFirstResponder()
            try await Task.sleep(for: .seconds(1.6))
            sampler.phase = "hide-words-2"
            field.resignFirstResponder()
            try await Task.sleep(for: .seconds(1.6))
            notes.append(contentsOf: sampler.animations)
            sampler.stop()
            try await Task.sleep(for: .seconds(8))
            try sampler.csv().write(toFile: "\(out)/\(run).csv", atomically: true, encoding: .utf8)
            try notes.joined(separator: "\n").write(toFile: "\(out)/\(run).txt", atomically: true, encoding: .utf8)
        }
        try await Self.turn(toLandscape: false)
    }

    /// The composer rebuilt one part at a time, from a bare field on the keyboard to the whole shell, with the space
    /// between the row and the keyboard measured at every rung (standing, and in every frame the keyboard is above where
    /// the row rests): the rung at which the space appears names its cause. Runs when `KHISSO_PROBE` is `ladder`, and
    /// writes `ladder.txt`.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["KHISSO_PROBE"] == "ladder", "set by keyboard-regression/probe.sh"))
    func theComposerRebuiltOnePartAtATime() async throws {
        let found = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.windows.first }.first
        let window = try #require(found)
        let services = Services(session: PreviewHarness().session())
        let socket = CGRect(x: 21, y: 817, width: 398, height: 48)
        let foot = window.bounds.maxY
        let long = "Can you check the quiz date again before Thursday and tell me which chapters it covers, with the room and the time, and whether the review session on Wednesday is still on"
        let rungs: [(name: String, rest: CGFloat, words: String, view: AnyView)] = [
            ("1 bare field, SwiftUI keyboard avoidance", foot - window.safeAreaInsets.bottom, "", AnyView(Color.clear.safeAreaInset(edge: .bottom, spacing: 0) { LadderField() })),
            ("2 bare field on the keyboard guide", foot, "", AnyView(LadderCarried(rest: .none) { LadderField() })),
            ("3 + glass, plus and send", foot, "Quiz", AnyView(LadderCarried(rest: .none) { LadderRow() })),
            ("4 + five lines of words", foot, long, AnyView(LadderCarried(rest: .none) { LadderRow() })),
            ("5 + resting in the dock, layout alone", socket.maxY, "", AnyView(LadderLaidOut(rest: socket.maxY) { LadderField() }.ignoresSafeArea())),
            ("6 + resting in the dock, carried", socket.maxY, "", AnyView(LadderComposer(socket: socket))),
            ("7 whole shell, thread", socket.maxY, long, AnyView(ShellHost(services: services, page: .thread("cse-431-specialist")).environment(\.scenePhase, .active))),
            ("8 whole shell, Talk to Dadi", socket.maxY, long, AnyView(ShellHost(services: services, page: .dadi).environment(\.scenePhase, .active))),
        ]
        var lines = ["rung | standing gap | gap while the keyboard is above the rest (min..max) | frames"]
        for rung in rungs {
            window.rootViewController = UIHostingController(rootView: rung.view)
            window.makeKeyAndVisible()
            try await Task.sleep(for: .seconds(rung.name.contains("shell") ? 6 : 1.5))
            guard let field = Self.field(in: window) else { lines.append("\(rung.name) | no field"); continue }
            let sampler = Sampler(window: window)
            sampler.start()
            field.becomeFirstResponder()
            try await Task.sleep(for: .seconds(1.2))
            if !rung.words.isEmpty { field.insertText(rung.words) }
            try await Task.sleep(for: .seconds(0.8))
            let standing = sampler.samples.last.map { $0.guide - $0.bottom } ?? .nan
            for _ in 0..<2 {
                field.resignFirstResponder()
                try await Task.sleep(for: .seconds(1.1))
                field.becomeFirstResponder()
                try await Task.sleep(for: .seconds(1.1))
            }
            field.resignFirstResponder()
            try await Task.sleep(for: .seconds(1.1))
            sampler.stop()
            let above = sampler.samples.filter { $0.guide > 100 && $0.bottom > 100 && $0.guide < rung.rest - 0.5 }.map { $0.guide - $0.bottom }
            lines.append(String(format: "%@ | %.1f | %.1f..%.1f | %d", rung.name, standing, above.min() ?? .nan, above.max() ?? .nan, above.count))
        }
        let out = "\(shotsDir)/../probe"
        try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
        try lines.joined(separator: "\n").write(toFile: "\(out)/ladder.txt", atomically: true, encoding: .utf8)
        window.rootViewController = UIHostingController(rootView: FieldBloom().ignoresSafeArea())
    }

    /// Home resolving in from the mark and blurring back out, over and over, as powering on and off does (the app's own
    /// transition over the fixture shell): where the tab bar, its accessory and the composer's words are drawn on every
    /// frame, and time for screenshots from the Mac. Runs only when `KHISSO_LOADIN` is set.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["KHISSO_LOADIN"] != nil, "set by keyboard-regression/loadin.sh"))
    func homeResolvesInWithItsDockInPlace() async throws {
        let services = Services(session: PreviewHarness().session())
        let found = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.windows.first }.first
        let window = try #require(found)
        let power = LoadInPower()
        let dark = ProcessInfo.processInfo.environment["KHISSO_LOADIN"] == "dark"
        window.rootViewController = UIHostingController(rootView: AnyView(LoadInHost(services: services, power: power).preferredColorScheme(dark ? .dark : .light).environment(\.scenePhase, .active)))
        window.makeKeyAndVisible()
        try await Task.sleep(for: .seconds(3))
        NSLog("KBPROBE READY loadin")
        var rows = ["ms,on,tabMinY,tabMaxY,accessoryMinX,accessoryMinY,accessoryMaxY,accessoryWidth,wordsMinX,wordsMinY,wordsMaxY"]
        let began = CACurrentMediaTime()
        func drawn(_ view: UIView?) -> CGRect {
            guard let view, view.window != nil else { return .null }
            let layer = view.layer.presentation() ?? view.layer
            return layer.convert(layer.bounds, to: window.layer.presentation() ?? window.layer)
        }
        func find(_ view: UIView, _ match: (UIView) -> Bool) -> UIView? {
            if match(view) { return view }
            for sub in view.subviews { if let found = find(sub, match) { return found } }
            return nil
        }
        for cycle in 0..<14 {
            power.on.toggle()
            let until = CACurrentMediaTime() + (power.on ? 1.5 : 1.0)
            while CACurrentMediaTime() < until {
                let bar = drawn(find(window) { $0 is UITabBar })
                let accessory = drawn(find(window) { String(describing: type(of: $0)).contains("Accessory") })
                let words = drawn(find(window) { ($0 as? UITextView)?.isEditable == true })
                rows.append(([(CACurrentMediaTime() - began) * 1000, power.on ? 1 : 0, bar.minY, bar.maxY, accessory.minX, accessory.minY, accessory.maxY, accessory.width, words.minX, words.minY, words.maxY] as [Double]).map { String(format: "%.1f", $0) }.joined(separator: ","))
                try await Task.sleep(for: .milliseconds(8))
            }
            _ = cycle
        }
        let out = "\(shotsDir)/../probe"
        try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
        try rows.joined(separator: "\n").write(toFile: "\(out)/loadin.csv", atomically: true, encoding: .utf8)
        power.on = false
        try await Task.sleep(for: .seconds(2))
    }

    private static func turn(toLandscape landscape: Bool) async throws {
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        let want: UIInterfaceOrientation = landscape ? .landscapeLeft : .portrait
        guard scene.effectiveGeometry.interfaceOrientation != want else { return }
        AppOrientation.allow(landscape ? .landscape : .portrait)
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: landscape ? .landscapeLeft : .portrait))
        try await Task.sleep(for: .seconds(2))
    }

    /// The composer's editable text view.
    static func field(in view: UIView) -> UITextView? {
        if let text = view as? UITextView, text.isEditable { return text }
        for sub in view.subviews { if let found = field(in: sub) { return found } }
        return nil
    }

    /// Every window of the app with its upper views, and the layers around the composer, by class and frame.
    private static func dump(window: UIWindow) -> String {
        var lines: [String] = []
        for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
            for other in scene.windows {
                lines.append("WINDOW \(type(of: other)) frame=\(other.frame) hidden=\(other.isHidden) level=\(other.windowLevel.rawValue)")
                if other !== window { views(other, depth: 1, limit: 7, into: &lines) }
            }
        }
        if let field = field(in: window) {
            lines.append("FIELD CHAIN")
            var layer: CALayer? = field.layer
            while let here = layer {
                let frame = here.convert(here.bounds, to: window.layer)
                lines.append("  \(type(of: here)) delegate=\(here.delegate.map { String(describing: type(of: $0)) } ?? "-") frame=\(frame) sublayers=\(here.sublayers?.count ?? 0)")
                layer = here.superlayer
            }
            // The composer's own subtree: the highest ancestor of the field that is still no wider or taller than the screen's lower half.
            lines.append("LOWER LAYERS")
            layers(window.layer, in: window, depth: 0, minY: window.bounds.height * 0.3, into: &lines)
        }
        return lines.joined(separator: "\n")
    }

    private static func views(_ view: UIView, depth: Int, limit: Int, into lines: inout [String]) {
        guard depth <= limit else { return }
        lines.append(String(repeating: "  ", count: depth) + "\(type(of: view)) frame=\(view.convert(view.bounds, to: nil)) hidden=\(view.isHidden)")
        for sub in view.subviews { views(sub, depth: depth + 1, limit: limit, into: &lines) }
    }

    private static func layers(_ layer: CALayer, in window: UIWindow, depth: Int, minY: CGFloat, into lines: inout [String]) {
        guard depth < 60, lines.count < 900 else { return }
        let frame = layer.convert(layer.bounds, to: window.layer)
        if frame.minY >= minY, frame.height < 200, frame.height > 20, frame.width > 100 {
            lines.append(String(repeating: " ", count: depth) + "\(type(of: layer)) delegate=\(layer.delegate.map { String(describing: type(of: $0)) } ?? "-") frame=\(frame) name=\(layer.name ?? "-") hidden=\(layer.isHidden) opacity=\(layer.opacity)")
        }
        for sub in layer.sublayers ?? [] { layers(sub, in: window, depth: depth + 1, minY: minY, into: &lines) }
    }
}

/// Reads the drawn positions on every display frame.
@MainActor
final class Sampler: NSObject {
    private let window: UIWindow
    private let guide = UIView()
    private let cover = UIView()
    /// The system's own animations on the guide, as first seen.
    var animations: [String] = []
    private var link: CADisplayLink?
    private var rows: [String] = []
    private var began: CFTimeInterval = 0
    var phase = "rest"
    private weak var field: UITextView?
    private weak var keyboard: UIView?

    init(window: UIWindow) {
        self.window = window
        super.init()
        cover.isUserInteractionEnabled = false
        cover.frame = window.bounds
        cover.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        window.addSubview(cover)
        guide.isHidden = true
        guide.translatesAutoresizingMaskIntoConstraints = false
        cover.addSubview(guide)
        cover.keyboardLayoutGuide.usesBottomSafeArea = false
        NSLayoutConstraint.activate([
            guide.topAnchor.constraint(equalTo: cover.keyboardLayoutGuide.topAnchor),
            guide.leadingAnchor.constraint(equalTo: cover.leadingAnchor),
            guide.widthAnchor.constraint(equalToConstant: 1),
            guide.heightAnchor.constraint(equalToConstant: 1),
        ])
    }

    func start() {
        rows = ["ms,phase,guide,keyboard,fieldMinX,fieldMinY,fieldMaxY,fieldWidth,clipMinY,clipMaxY,glassMinX,glassMinY,glassMaxY,glassWidth,glassClass"]
        began = CACurrentMediaTime()
        let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    func stop() {
        link?.invalidate()
        link = nil
        cover.removeFromSuperview()
    }

    func csv() -> String { rows.joined(separator: "\n") }

    /// Every frame's keyboard top and the row's bottom edge: its glass, or under the words' own padding where it has none.
    private(set) var samples: [(guide: CGFloat, bottom: CGFloat)] = []

    /// The newest frame's row.
    var last: String { rows.last ?? "" }

    private func drawn(_ layer: CALayer) -> CGRect {
        let shown = layer.presentation() ?? layer
        return shown.convert(shown.bounds, to: window.layer.presentation() ?? window.layer)
    }

    /// The keyboard's own host view, in whichever window holds it.
    private func findKeyboard() -> UIView? {
        func host(in view: UIView, depth: Int) -> UIView? {
            if String(describing: type(of: view)).contains("InputSetHostView") { return view }
            guard depth < 8 else { return nil }
            for sub in view.subviews { if let found = host(in: sub, depth: depth + 1) { return found } }
            return nil
        }
        for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
            for other in scene.windows where other !== window {
                if let found = host(in: other, depth: 0) { return found }
            }
        }
        return nil
    }

    /// The glass behind the words: the nearest layer up the field's chain, or beside it, that is wider than the field and
    /// about a row tall.
    private func glass(of field: UITextView) -> (CGRect, String)? {
        var layer = field.layer.superlayer
        while let here = layer {
            let name = here.delegate.map { String(describing: type(of: $0)) } ?? "-"
            if name.contains("Glass") { return (drawn(here), name) }
            layer = here.superlayer
        }
        // No glass of its own: the nearest ancestor wider than the words.
        let words = drawn(field.layer)
        layer = field.layer.superlayer
        while let here = layer {
            let frame = drawn(here)
            if frame.width > words.width + 8, frame.height < 300 { return (frame, "ancestor") }
            layer = here.superlayer
        }
        return nil
    }

    @objc private func tick(_ frame: CADisplayLink) {
        if field == nil { field = KeyboardProbe.field(in: window) }
        if keyboard == nil { keyboard = findKeyboard() }
        let guideTop = drawn(guide.layer).minY
        for key in guide.layer.animationKeys() ?? [] {
            guard let animation = guide.layer.animation(forKey: key) else { continue }
            var line = "\(phase) \(key) \(type(of: animation)) duration=\(animation.duration)"
            if let spring = animation as? CASpringAnimation { line += " mass=\(spring.mass) stiffness=\(spring.stiffness) damping=\(spring.damping) velocity=\(spring.initialVelocity) settling=\(spring.settlingDuration)" }
            if let basic = animation as? CABasicAnimation { line += " from=\(String(describing: basic.fromValue)) to=\(String(describing: basic.toValue)) additive=\(basic.isAdditive) timing=\(String(describing: basic.timingFunction))" }
            if !animations.contains(line) { animations.append(line) }
        }
        var keyboardTop = CGFloat.nan
        if let keyboard, let host = keyboard.window {
            let shown = keyboard.layer.presentation() ?? keyboard.layer
            keyboardTop = shown.convert(shown.bounds, to: host.layer.presentation() ?? host.layer).minY
        }
        var cells = [String(format: "%.1f", (frame.timestamp - began) * 1000), phase, String(format: "%.2f", guideTop), String(format: "%.2f", keyboardTop)]
        if let field {
            let words = drawn(field.layer)
            cells += [words.minX, words.minY, words.maxY, words.width].map { String(format: "%.2f", $0) }
            let clip = field.layer.superlayer?.superlayer.map { drawn($0) } ?? .null
            cells += [clip.minY, clip.maxY].map { String(format: "%.2f", $0) }
            var bottom = words.maxY + Spacing.x3
            if let (frame, name) = glass(of: field) {
                cells += [frame.minX, frame.minY, frame.maxY, frame.width].map { String(format: "%.2f", $0) } + [name]
                if name.contains("Glass") { bottom = frame.maxY }
            }
            samples.append((guideTop, bottom))
        }
        rows.append(cells.joined(separator: ","))
    }
}

/// Whether the fixture Home is on, as the connection's power is.
@MainActor
@Observable
final class LoadInPower {
    var on = false
}

/// The app's shell around a fixture Home: the field alone while off, Home resolving in through the app's own veil when on.
struct LoadInHost: View {
    let services: Services
    let power: LoadInPower

    var body: some View {
        ZStack {
            FieldBloom().ignoresSafeArea()
            if power.on {
                ShellHost(services: services, page: .dadi)
                    .transition(.modifier(active: Veiled(progress: 1), identity: Veiled(progress: 0)).animation(.easeInOut(duration: 0.55)))
            }
        }
        .animation(Motion.settle, value: power.on)
    }
}

/// The ladder's bare row: a growing field with the composer's own padding and nothing else.
struct LadderField: View {
    @State private var text = ""

    var body: some View {
        TextField("Message", text: $text, axis: .vertical)
            .lineLimit(1...6)
            .padding(.vertical, Spacing.x3)
            .padding(.horizontal, Spacing.x4)
            .frame(minHeight: ComposerPlacement.rowHeight)
            .padding(.horizontal, ComposerPlacement.margin)
    }
}

/// The ladder's open row: the composer's glass, plus and send around the field.
struct LadderRow: View {
    @State private var text = ""
    @State private var files: [DraftFile] = []
    @State private var problem: String?
    @FocusState private var focused: Bool

    var body: some View {
        ComposerRow(text: $text, files: $files, prompt: "Message", label: "Message", subject: "", mark: false, working: false, busy: false, enabled: true,
                    open: true, morph: 1, minHeight: ComposerPlacement.rowHeight, focused: $focused, problem: $problem) {}
            .padding(.horizontal, ComposerPlacement.margin)
    }
}

/// A row at the foot of the carrier's canvas, resting at `rest`.
struct LadderCarried<Row: View>: View {
    let rest: ComposerPlacement.Rest
    @ViewBuilder let row: Row
    @State private var stage = ComposerStage()

    var body: some View {
        ComposerCarrier(stage: stage, rest: rest) {
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                row
            }
            .ignoresSafeArea()
        }
        .ignoresSafeArea()
    }
}

/// The whole composer over a socket that stands still, with no shell around it.
struct LadderComposer: View {
    let socket: CGRect
    @State private var stage = ComposerStage()
    @State private var text = ""
    @State private var files: [DraftFile] = []
    @State private var focusing = false

    var body: some View {
        ComposerCarrier(stage: stage, rest: stage.rest) {
            Composer(stage: stage, subject: "", text: $text, files: $files, placeholder: "Message", brief: "Message", mark: false, working: false, busy: false,
                     enabled: true, focusing: $focusing) {} send: {}
        }
        .ignoresSafeArea()
        .onAppear { stage.socket = socket }
    }
}

/// A row on the keyboard guide and never below `rest`, by layout constraints alone: what the system does with them when
/// nothing gives the row the keyboard's path.
struct LadderLaidOut<Row: View>: UIViewControllerRepresentable {
    let rest: CGFloat
    @ViewBuilder let row: Row

    func makeUIViewController(context: Context) -> UIViewController {
        let controller = UIViewController()
        let host = UIHostingController(rootView: VStack(spacing: 0) { Spacer(minLength: 0); row }.ignoresSafeArea())
        host.safeAreaRegions = []
        host.view.backgroundColor = .clear
        controller.addChild(host)
        host.view.translatesAutoresizingMaskIntoConstraints = false
        controller.view.addSubview(host.view)
        host.didMove(toParent: controller)
        controller.view.keyboardLayoutGuide.usesBottomSafeArea = false
        let tie = host.view.bottomAnchor.constraint(equalTo: controller.view.keyboardLayoutGuide.topAnchor)
        tie.priority = .defaultHigh
        NSLayoutConstraint.activate([
            host.view.leadingAnchor.constraint(equalTo: controller.view.leadingAnchor),
            host.view.widthAnchor.constraint(equalTo: controller.view.widthAnchor),
            host.view.heightAnchor.constraint(equalTo: controller.view.heightAnchor),
            host.view.bottomAnchor.constraint(lessThanOrEqualTo: controller.view.topAnchor, constant: rest),
            tie,
        ])
        return controller
    }

    func updateUIViewController(_ controller: UIViewController, context: Context) {}
}
