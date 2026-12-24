import Testing
import UIKit
@testable import Khisso

/// What a hold menu draws and what VoiceOver offers from the same lines.
@MainActor @Suite struct HoldItemTests {
    @Test func aSubmenuDrawsAsAMenuAndVoiceOverNamesEachOfItsLines() {
        var ran: [String] = []
        let sections = [
            [HoldItem(title: "Light settings", symbol: "slider.horizontal.3") { ran.append("settings") }],
            [HoldItem(title: "Brightness", symbol: "sun.max", children: [
                HoldItem(title: "100%") { ran.append("100") },
                HoldItem(title: "50%") { ran.append("50") },
            ])],
        ]
        let actions = HoldItem.actions(sections)
        #expect(actions.map(\.title) == ["Light settings", "Brightness, 100%", "Brightness, 50%"])
        actions[2].perform?()
        #expect(ran == ["50"])

        let brightness = sections[1][0].element() as? UIMenu
        #expect(brightness?.title == "Brightness")
        #expect(brightness?.children.count == 2)
    }

    @Test func aCheckedLineIsOnAndADestructiveOneIsRed() {
        let tag = HoldItem(title: "Kitchen", checked: true) {}.element() as? UIAction
        #expect(tag?.state == .on)
        let stop = HoldItem(title: "Stop", destructive: true) {}.element() as? UIAction
        #expect(stop?.attributes.contains(.destructive) == true)
        #expect(stop?.state == .off)
    }

    @Test func fileLinksOfferTheSameCopiesHeldAndInTheirMoreMenu() {
        let link = FileLink(path: "/home/ankur/Documents/plan.pdf", folder: false)
        #expect(FileLinkCopies.items(link).map(\.title) == ["Copy link", "Copy path"])
    }
}
