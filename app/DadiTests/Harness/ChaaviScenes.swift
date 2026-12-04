import SwiftUI
@testable import Khisso

extension Scenes {
    /// The Chaavi page in its states: the list on the dock, locked and unlocked gates, empty, unreachable and loading vaults, the
    /// item sheet with one secret and with several, the smart copy menu, large type and landscape. Face ID is stubbed and every
    /// secret is a stub value.
    @MainActor
    static func chaavi(_ services: Services) -> [Scene] {
        func shot(_ name: String, _ mode: String = "ok", unlocked: Bool = false, wait: TimeInterval = 4, dark: Bool = false, type: DynamicTypeSize = .large, landscape: Bool = false, pressed: Bool = false, steps: [Step] = []) -> Scene {
            let view = AnyView(ChaaviModeHost(services: services, mode: mode, unlocked: unlocked).dynamicTypeSize(type).environment(\.holdCardShown, pressed))
            return Scene(name: name, view: dark ? AnyView(DarkHost { view }) : view, wait: wait, landscape: landscape, steps: steps)
        }
        func sheet(_ name: String, _ id: String, unlocked: Bool = false, revealed: Bool = false, dark: Bool = false, type: DynamicTypeSize = .large) -> Scene {
            let view = AnyView(ChaaviItemHost(services: services, itemId: id, unlocked: unlocked, revealed: revealed).background(Color.boneRaised).dynamicTypeSize(type))
            return Scene(name: name, view: dark ? AnyView(DarkHost { view }) : view, wait: 4)
        }
        return [
            shot("chaaviLocked"),
            shot("chaaviUnlocked", unlocked: true),
            shot("chaaviUnlockedDark", unlocked: true, dark: true),
            shot("chaaviPressed", unlocked: true, pressed: true),
            shot("chaaviPressedDark", unlocked: true, dark: true, pressed: true),
            shot("chaaviEmpty", "empty"),
            shot("chaaviError", "fail"),
            shot("chaaviLoading", "hang", wait: 2.5),
            shot("chaaviXXL", unlocked: true, wait: 6, type: .accessibility2),
            sheet("chaaviSheetSingle", "i5"),
            sheet("chaaviSheetUsername", "i4", unlocked: true, revealed: true),
            sheet("chaaviSheetSeveral", "i1", unlocked: true),
            sheet("chaaviSheetCard", "i7"),
            sheet("chaaviSheetSeveralDark", "i1", dark: true),
            sheet("chaaviSheetXXL", "i1", type: .accessibility2),
            shot("chaaviLandscapeOpen", unlocked: true, wait: 5, landscape: true),
            shot("chaaviLandscapeDark", dark: true, landscape: true),
        ]
    }
}
