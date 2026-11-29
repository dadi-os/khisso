import SwiftUI

/// dadi for iPhone. The root moves through Join, Connecting and Home as the
/// connection changes, carrying the દાદી wordmark from Join to Connecting, and the app
/// relays for the watch app.
@main
struct DadiApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var connection: Connection
    @State private var relay: WatchRelay
    @Environment(\.scenePhase) private var scenePhase
    @Namespace private var wordmark
    /// An unstarted connection that `-holdConnecting` (debug builds) shows the Connecting screen for.
    @State private var held = Connection()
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
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let elapsed = connection.interruptedAt.map { context.date.timeIntervalSince($0) } ?? 0
            let presentation = ReconnectPresentation.of(connection.state, everOnline: connection.everOnline, elapsed: elapsed)
            if presentation == .splash {
                ConnectingView(connection: connection, wordmark: wordmark)
                    .onAppear { AppOrientation.allow(OrientationPolicy.mask(for: .connecting)) }
                    .transition(.opacity)
            } else if let services = connection.services {
                HomeView(services: services, online: presentation == .none)
                    .onAppear { AppOrientation.allow(OrientationPolicy.mask(for: .home)) }
                    .reconnecting(presentation, retry: connection.retry)
                    .transition(.opacity)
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
            .animation(Motion.settle, value: connection.state)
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
