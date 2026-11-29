/// The architecture rules' existing offenders. Each list only shrinks: a new offender fails its rule, and so does an
/// entry that no longer offends, until it is deleted.
enum ArchitectureAllowlist {
    /// Non-private types and functions without a `///` comment, as `path::kind name`.
    static let undocumented: Set<String> = []
    /// View files over the line limit, with the length each may not grow past.
    static let longFiles: [String: Int] = [
        "Components/CameraPanel.swift": 343,
        "Features/Chaavi/ChaaviPage.swift": 442,
        "Features/Ghar/GharLayout.swift": 303,
        "Features/Ghar/TagPage.swift": 304,
        "Features/Home/PhoneHome.swift": 549,
        "Features/Join/JoinView.swift": 362,
        "Features/Planner/ChecklistView.swift": 345,
        "Features/Planner/DayView.swift": 384,
        "Features/Planner/WeekView.swift": 419,
        "Features/System/SystemPage.swift": 407,
        "Features/Thread/ThreadView.swift": 385,
    ]
    /// Design, Core, Components or Stores files that use a Features type, as `path uses Type`.
    static let sharedUsingFeatures: Set<String> = [
        "Stores/ChaaviStore.swift uses SiteIcons",
        "Stores/ChaaviStore.swift uses VaultLock",
        "Stores/GharStore.swift uses LightPreset",
    ]
    /// Features files that use another feature's type, as `path uses Type of Domain`.
    static let featuresUsingFeatures: Set<String> = [
        "Features/Ghar/TagPage.swift uses NameBubble of Home",
        "Features/Home/PhoneHome.swift uses AgentSheet of Agent",
        "Features/Home/PhoneHome.swift uses ChaaviDrawer of Chaavi",
        "Features/Home/PhoneHome.swift uses ChaaviPage of Chaavi",
        "Features/Home/PhoneHome.swift uses ChatsDrawer of Dadi",
        "Features/Home/PhoneHome.swift uses ChatsView of Dadi",
        "Features/Home/PhoneHome.swift uses DockAccessory of Thread",
        "Features/Home/PhoneHome.swift uses DockPresentation of Thread",
        "Features/Home/PhoneHome.swift uses GharDrawer of Ghar",
        "Features/Home/PhoneHome.swift uses GharPage of Ghar",
        "Features/Home/PhoneHome.swift uses PlannerDrawer of Planner",
        "Features/Home/PhoneHome.swift uses PlannerPage of Planner",
        "Features/Home/PhoneHome.swift uses PlannerRoute of Planner",
        "Features/Home/PhoneHome.swift uses RouterCompose of Dadi",
        "Features/Home/PhoneHome.swift uses RouterDock of Dadi",
        "Features/Home/PhoneHome.swift uses RouterMark of Dadi",
        "Features/Home/PhoneHome.swift uses SystemDrawer of System",
        "Features/Home/PhoneHome.swift uses SystemPage of System",
        "Features/Home/PhoneHome.swift uses ThreadAccessory of Thread",
        "Features/Home/PhoneHome.swift uses ThreadDrafts of Thread",
        "Features/Home/PhoneHome.swift uses ThreadView of Thread",
        "Features/System/SystemPage.swift uses TaskRow of Agent",
        "Features/Thread/DockAccessory.swift uses RouterDock of Dadi",
        "Features/Thread/DockAccessory.swift uses RouterDockBar of Dadi",
        "Features/Thread/HostPin.swift uses BrowserWindow of Agent",
        "Features/Thread/HostPin.swift uses Reload of Planner",
        "Features/Thread/HostPin.swift uses TaskTerminal of Agent",
        "Features/Thread/ThreadView.swift uses Standing of Agent",
    ]
    /// Files that declare no type or extension named like the file.
    static let filesNamedUnlikeTheirTypes: Set<String> = []
}
