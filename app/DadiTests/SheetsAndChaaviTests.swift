import Foundation
import Testing
import UIKit
@testable import Khisso

/// Chaavi's eight item types (`ItemType::ALL` in chaavi/src/dadi/schemas.rs) each have a name and one symbol that exists in iOS.
struct ChaaviTypeIconTests {
    /// Chaavi's list, copied so a type added there fails here until it is mapped.
    private let chaaviTypes = ["login", "note", "card", "identity", "sshKey", "bankAccount", "driversLicense", "passport"]

    @Test func everyChaaviTypeIsListedAndMapped() {
        #expect(Set(ChaaviItem.types) == Set(chaaviTypes))
        #expect(ChaaviItem.types.count == chaaviTypes.count)
        for type in chaaviTypes {
            #expect(ChaaviTypeIcon.symbols[type] != nil, "\(type) has no symbol")
        }
    }

    @Test func everySymbolExistsInIOS() {
        for (type, symbol) in ChaaviTypeIcon.symbols {
            #expect(UIImage(systemName: symbol) != nil, "\(type): \(symbol) is not an SF Symbol")
        }
        #expect(UIImage(systemName: ChaaviTypeIcon.vault) != nil)
        #expect(UIImage(systemName: ChaaviTypeIcon.unknown) != nil)
    }

    @Test func everyTypeHasItsOwnSymbolAndReadsByName() {
        #expect(Set(ChaaviTypeIcon.symbols.values).count == chaaviTypes.count)
        for type in chaaviTypes {
            #expect(ChaaviItem.kindName(type) != "Item")
            #expect(ChaaviItem.kindPlural(type) != "Items")
        }
    }
}

/// The breadcrumb keeps the first step and the last few, and the Chaavi and box trails feed it every place from the top.
struct BreadcrumbTests {
    @Test func nothingCollapsesWhenEveryStepFits() {
        #expect(Breadcrumb.collapse(4, fits: 4) == (4, 0))
        #expect(Breadcrumb.collapse(4, fits: 9) == (4, 0))
    }

    @Test func aNarrowTrailKeepsTheFirstStepAndTheLastFewMinusOne() {
        #expect(Breadcrumb.collapse(7, fits: 4) == (1, 3))
        #expect(Breadcrumb.collapse(5, fits: 3) == (1, 2))
    }

    @Test func theFirstAndCurrentStepAlwaysShow() {
        #expect(Breadcrumb.collapse(5, fits: 0) == (1, 1))
        #expect(Breadcrumb.collapse(5, fits: 1) == (1, 1))
        #expect(Breadcrumb.collapse(2, fits: 0) == (2, 0))
    }

    @Test func aFoldersAncestorsAreTheFoldersAboveItNearestFirst() {
        #expect(FolderTree.ancestors(of: "A/B/C").map(\.path) == ["A/B", "A"])
        #expect(FolderTree.ancestors(of: "A/B/C").map(\.name) == ["B", "A"])
        #expect(FolderTree.ancestors(of: "A").isEmpty)
    }

    @Test func aBoxPathTrailsFromHome() {
        #expect(BoxLink.trail(of: "/var/home/dadi/Inbox/2026-11").map(\.path) == ["/var/home/dadi", "/var/home/dadi/Inbox", "/var/home/dadi/Inbox/2026-11"])
        #expect(BoxLink.trail(of: "/var/home/dadi").map(\.path) == ["/var/home/dadi"])
        #expect(BoxLink.trail(of: "/srv/data").map(\.path) == ["/", "/srv", "/srv/data"])
    }
}

/// System leaves asleep helper tasks out of its list and counts.
struct SystemTasksTests {
    private func task(_ id: String, _ status: String, at: String) throws -> NasTask {
        let json = #"{"task":"task/browser/\#(id)","kind":"browser","owner":"a","purpose":"p","status":"\#(status)","resource":null,"state":"s","last_activity":"\#(at)"}"#
        return try ServiceJSON.decoder.decode(NasTask.self, from: Data(json.utf8))
    }

    @MainActor
    @Test func dropsAsleepAndKeepsTheRestNewestFirst() throws {
        let all = [
            try task("old", "working", at: "2026-11-09T09:00:00Z"),
            try task("zz", "asleep", at: "2026-11-09T12:00:00Z"),
            try task("new", "stopped", at: "2026-11-09T11:00:00Z"),
            try task("mid", "asking", at: "2026-11-09T10:00:00Z"),
            try task("p", "paused", at: "2026-11-09T08:00:00Z"),
            try task("i", "idle", at: "2026-11-09T07:00:00Z"),
        ]
        #expect(SystemStore.awake(all).map(\.status) == ["stopped", "asking", "working", "paused", "idle"])
    }
}

/// Facts and situation lines of the sheets rebuilt on the shared anatomy.
@MainActor
struct SheetContentTests {
    private func device(online: Bool, on: Bool?, brightness: Double?) throws -> GharDevice {
        let state = [on.map { #""on":{"value":\#($0)}"# }, brightness.map { #""brightness":{"value":\#($0)}"# }].compactMap { $0 }.joined(separator: ",")
        let json = #"{"id":"d","name":"Desk lamp","kind":"light","tags":[],"capabilities":[{"capability":"on_off","config":{}},{"capability":"level","config":{}}],"online":\#(online),"state":{\#(state)}}"#
        return try JSONDecoder().decode(GharDevice.self, from: Data(json.utf8))
    }

    @Test func aLightsSituationIsItsStateAndBrightness() throws {
        #expect(LightSheet.situation(try device(online: true, on: true, brightness: 80)).text == "On · 80%")
        #expect(LightSheet.situation(try device(online: true, on: false, brightness: 80)).text == "Off")
        let offline = LightSheet.situation(try device(online: false, on: true, brightness: 80))
        #expect(offline.text == "Unreachable" && offline.tone == .late)
    }

    @Test func thePickerHeaderCountsWhatIsChosen() {
        #expect(DevicePicker.summary(chosen: 0) == "Choose lights")
        #expect(DevicePicker.summary(chosen: 1) == "1 light chosen")
        #expect(DevicePicker.summary(chosen: 3) == "3 lights chosen")
    }

    private func task(status: String, state: String, url: String? = nil) throws -> NasTask {
        let active = url.map { #","active_url":"\#($0)""# } ?? ""
        let json = #"{"task":"task/browser/3","kind":"browser","owner":"cse","purpose":"Check grades","status":"\#(status)","resource":"1","state":"\#(state)","last_activity":"2026-11-09T10:00:00Z"\#(active)}"#
        return try ServiceJSON.decoder.decode(NasTask.self, from: Data(json.utf8))
    }

    @Test func aTaskSheetListsOnlyTrueFacts() throws {
        let working = try task(status: "working", state: "Opening the page", url: "https://a.dev/x")
        #expect(TaskSheet.facts(of: working, owner: "CSE").map(\.label) == ["Agent", "Task", "Now", "Page", "Last active"])
        let asking = try task(status: "asking", state: "Which term?")
        #expect(TaskSheet.facts(of: asking, owner: "CSE").map(\.label) == ["Agent", "Task", "Last active"])
        #expect(TaskSheet.situation(of: asking, owner: "CSE").text == "Waiting on CSE")
    }

    @Test func theAgentRailLeadsWithReplyOrOpenThreadAndOffersStopOnlyWhenThereIsSomethingToStop() {
        func titles(replying: Bool, stoppable: Bool, stopping: Bool = false) -> [String] {
            AgentSheet.rail(replying: replying, stoppable: stoppable, stopping: stopping, openThread: {}, toggleStop: {}).map {
                if case .action(let title, _, _, _, _) = $0 { title } else { "" }
            }
        }
        #expect(titles(replying: true, stoppable: false) == ["Reply"])
        #expect(titles(replying: false, stoppable: true) == ["Open thread", "Stop"])
        #expect(titles(replying: false, stoppable: false, stopping: true) == ["Open thread", "Stopping…"])
    }
}

/// A thread's viewfinder attaches its several-photo pictures however it is closed.
@MainActor
struct ThreadDraftCameraTests {
    private func photo() -> DraftFile {
        DraftFile(name: "photo.jpg", mediaType: "image/jpeg", url: URL(filePath: "/tmp/photo.jpg"))
    }

    @Test func closingTheViewfinderAttachesWhatWasTaken() {
        let draft = ThreadDraft()
        draft.attaching = .camera
        draft.shots.toggle()
        _ = draft.shots.take(photo())
        _ = draft.shots.take(photo())
        #expect(draft.files.isEmpty)
        draft.attaching = nil
        #expect(draft.files.count == 2)
        #expect(draft.shots.held.isEmpty)
    }

    @Test func switchingToTheLibraryClosesTheViewfinderAndKeepsThePictures() {
        let draft = ThreadDraft()
        draft.attaching = .camera
        draft.shots.toggle()
        _ = draft.shots.take(photo())
        draft.attaching = .library
        #expect(draft.files.count == 1)
    }

    @Test func openingTheViewfinderDropsNothing() {
        let draft = ThreadDraft()
        draft.attaching = .camera
        draft.shots.toggle()
        _ = draft.shots.take(photo())
        draft.attaching = .camera
        #expect(draft.files.isEmpty && draft.shots.held.count == 1)
    }
}
