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
        UITabBarItem.appearance().badgeColor = UIColor(Color.sageDeep)
    }

    /// Home as the connection allows: the full-screen connecting view until the first connection, then Home, which stays on screen
    /// under the quiet reconnecting state while the node comes back.
    private func shell(_ connection: Connection) -> some View {
        Group {
            let elapsed = connection.interruptedAt.map { clock.timeIntervalSince($0) } ?? 0
            let presentation = ReconnectPresentation.of(connection.state, everOnline: connection.everOnline, elapsed: elapsed)
            if presentation == .splash {
                // After Home has blurred away, so powering off reads as Home going and the mark arriving.
                ConnectingView(connection: connection, wordmark: wordmark)
                    .onAppear { AppOrientation.allow(OrientationPolicy.mask(for: .connecting)) }
                    .transition(.asymmetric(insertion: .opacity.animation(reduced ? nil : Motion.settle.delay(0.3)), removal: .opacity))
            } else if let services = connection.services {
                HomeView(services: services, online: presentation == .none)
                    .onAppear { AppOrientation.allow(OrientationPolicy.mask(for: .home)) }
                    .reconnecting(presentation, reconnect: connection.connect)
                    .environment(connection)
                    .transition(reduced ? .opacity : .asymmetric(insertion: .opacity, removal: .modifier(active: BlurredAway(gone: true), identity: BlurredAway(gone: false))))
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
            ZStack {
                if (holding ? held : connection).state == .needsSetup {
                    JoinView(connection: connection, wordmark: wordmark)
                        .transition(.opacity)
                } else {
                    shell(holding ? held : connection)
                }
            }
            .animation(reduced ? nil : Motion.settle, value: connection.state)
            .task {
                connection.start()
                await connection.watch()
            }
            .onChange(of: scenePhase) { _, phase in
                guard phase == .active else { return }
                connection.refresh()
                Task { await relay.push() }
            }
        }
    }
}

/// Home leaving for the mark: it blurs and fades away as one.
private struct BlurredAway: ViewModifier {
    let gone: Bool

    func body(content: Content) -> some View {
        content.blur(radius: gone ? 24 : 0).opacity(gone ? 0 : 1).scaleEffect(gone ? 0.98 : 1)
    }
}
