/// The architecture rules' existing offenders. Each list only shrinks: a new offender fails its rule, and so does an
/// entry that no longer offends, until it is deleted.
enum ArchitectureAllowlist {
    /// Non-private types and functions without a `///` comment, as `path::kind name`.
    static let undocumented: Set<String> = []
    /// View files over the line limit, with the length each may not grow past.
    static let longFiles: [String: Int] = [
        "Components/Thread/CameraPanel.swift": 343,
        "Features/Ghar/TagPage.swift": 304,
        "App/PhoneHome.swift": 549,
        "Features/Join/JoinView.swift": 362,
        "Features/Planner/ChecklistView.swift": 345,
        "Features/Planner/DayView.swift": 384,
        "Features/Planner/WeekView.swift": 419,
        "Features/System/SystemPage.swift": 407,
        "Features/Thread/ThreadView.swift": 385,
    ]
    /// Design, Core, Components or Stores files that use a Features type, as `path uses Type`.
    static let sharedUsingFeatures: Set<String> = []
    /// Features files that use another feature's type, as `path uses Type of Domain`.
    static let featuresUsingFeatures: Set<String> = []
    /// Files that declare no type or extension named like the file.
    static let filesNamedUnlikeTheirTypes: Set<String> = []
}
