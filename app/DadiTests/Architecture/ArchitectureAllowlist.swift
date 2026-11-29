/// The architecture rules' existing offenders. Each list only shrinks: a new offender fails its rule, and so does an
/// entry that no longer offends, until it is deleted.
enum ArchitectureAllowlist {
    /// Non-private types and functions without a `///` comment, as `path::kind name`.
    static let undocumented: Set<String> = []
    /// View files over the line limit, with the length each may not grow past.
    static let longFiles: [String: Int] = [
        "Components/Thread/CameraPanel.swift": 323,
        "App/PhoneHome.swift": 482,
        "Features/System/SystemPage.swift": 334,
        "Features/Thread/ThreadView.swift": 364,
    ]
    /// Design, Core, Components or Stores files that use a Features type, as `path uses Type`.
    static let sharedUsingFeatures: Set<String> = []
    /// Features files that use another feature's type, as `path uses Type of Domain`.
    static let featuresUsingFeatures: Set<String> = []
    /// Files that declare no type or extension named like the file.
    static let filesNamedUnlikeTheirTypes: Set<String> = []
    /// Features and Components files that mention a service client, as `path`. Each needs a reason here.
    static let featuresUsingClients: Set<String> = [
        // The watch relay is a background service, not a view: it answers the watch from the phone's connection even when Home
        // (which owns the stores) has never been on screen, so it reads through `Services` directly.
        "Features/Watch/WatchRelay.swift",
    ]
}
