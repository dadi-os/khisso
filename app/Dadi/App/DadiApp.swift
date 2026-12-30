import SwiftUI

/// dadi for iPhone. The root moves through Join, Connecting and Home as the
/// connection changes, carrying the દાદી wordmark from Join to Connecting, and the app
/// relays for the watch app.
@main
struct DadiApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var connection: Connection
    /// The time the reconnecting states measure from; it ticks each second only while the connection is interrupted.
    @State private var clock = Date.now
    @State private var relay: WatchRelay
    @Environment(\.scenePhase) private var scenePhase
    @Namespace private var wordmark
    /// An unstarted connection that `-holdConnecting` (debug builds) shows the Connecting screen for; with `-holdFailed`, a
    /// failed attempt's screen.
    @State private var held = Connection(showing: CommandLine.arguments.contains("-holdFailed") ? .failed : .connecting(detail: nil))
    @ReducedMotion private var reduced
    /// How Home blurs out to the mark and resolves back in: one progress over a little over half a second.
    private static let veil = Animation.easeInOut(duration: 0.55)
    private var holding: Bool {
        #if DEBUG
        CommandLine.arguments.contains("-holdConnecting")
        #else
        false
        #endif
    }

    init() {
        let connection = Connection()
        _connection = State(initialValue: connection)
        let relay = WatchRelay(connection: connection)
        relay.activate()
        _relay = State(initialValue: relay)
        let item = UITabBarItemAppearance()
        for state in [item.normal, item.selected] { state.badgeBackgroundColor = UIColor(Color.sageDeep) }
        let bar = UITabBarAppearance()
        (bar.stackedLayoutAppearance, bar.inlineLayoutAppearance, bar.compactInlineLayoutAppearance) = (item, item, item)
        (UITabBar.appearance().standardAppearance, UITabBar.appearance().scrollEdgeAppearance) = (bar, bar)
        #if DEBUG && targetEnvironment(simulator)
        LandingLog.startIfAsked()
        #endif
    }

    /// Home as the connection allows: the full-screen connecting view until the first connection, then Home, which stays on screen
    /// under the quiet reconnecting state while the node comes back.
    private func shell(_ connection: Connection) -> some View {
        Group {
            let elapsed = connection.interruptedAt.map { clock.timeIntervalSince($0) } ?? 0
            let presentation = ReconnectPresentation.of(connection.state, everOnline: connection.everOnline, elapsed: elapsed)
            if presentation == .splash {
                // The mark arrives once Home has blurred most of the way out, and leaves fading and growing a touch as Home
                // resolves in under it.
                ConnectingView(connection: connection, wordmark: wordmark)
                    .onAppear { AppOrientation.allow(OrientationPolicy.mask(for: .connecting)) }
                    .transition(reduced ? .opacity : .asymmetric(insertion: .opacity.animation(Self.veil.delay(0.35)),
                                                                 removal: AnyTransition(Drift(scale: 1.06)).animation(Self.veil)))
            } else if let services = connection.services {
                HomeView(services: services, online: presentation == .none)
                    .onAppear { AppOrientation.allow(OrientationPolicy.mask(for: .home)) }
                    .reconnecting(presentation, reconnect: connection.connect)
                    .environment(connection)
                    .transition(reduced ? .opacity : .modifier(active: Veiled(progress: 1), identity: Veiled(progress: 0)).animation(Self.veil))
            }
        }
        .task(id: connection.interruptedAt) {
            // The reconnecting states step by seconds since the connection dropped, so the clock ticks only while it is down;
            // a TimelineView here redrew Home and every page once a second all the time.
            while connection.interruptedAt != nil {
                clock = .now
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
            }
        }
    }

    var body: some Scene {
        WindowGroup {
            #if DEBUG
            if let page = FixtureLaunch.page {
                FieldBloom().ignoresSafeArea().task { FixtureLaunch.mount(page) }
            } else if FixtureLaunch.hostsTests {
                FieldBloom().ignoresSafeArea()
            } else {
                root
            }
            #else
            root
            #endif
        }
    }

    /// Join, Connecting or Home, as the connection is.
    private var root: some View {
        ZStack {
            if (holding ? held : connection).state == .needsSetup {
                JoinView(connection: connection, wordmark: wordmark)
                    .transition(.opacity)
            } else {
                shell(holding ? held : connection)
            }
        }
        .dadiAnimation(Motion.settle, value: connection.state)
        .task {
            connection.start()
            await connection.watch()
        }
        .task(id: connection.state == .connected) {
            if connection.state == .connected, let hath = connection.services?.hath { await delegate.push.connected(hath: hath) }
            if connection.state == .connected, Engine.reachesExtensions { await FilesDomain.add() }
        }
        .onChange(of: connection.state) { old, state in
            if state == .needsSetup, old != .needsSetup {
                Task { await delegate.push.forgotten() }
                Task { await CredentialIdentities.clear() }
                Task { await FilesDomain.remove() }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            connection.refresh()
            Task { await relay.push() }
            Task { await delegate.push.foreground() }
        }
        .environment(delegate.push)
    }
}

/// Home between sharp (0) and gone (1): one progress drives its blur and its fade, so powering off blurs it out gradually
/// and connecting resolves it in from a blur, and a reversal mid-way carries on from where it is. Nothing here moves or
/// scales Home: under a scale effect the system's tab bar is laid out without the bottom safe area, so the dock stood
/// 34 pt high for as long as the veil ran and hopped down when it ended.
struct Veiled: ViewModifier {
    let progress: Double

    func body(content: Content) -> some View {
        content.blur(radius: 24 * progress).opacity(1 - progress)
    }
}
