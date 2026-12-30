import Foundation
import Testing
@testable import Khisso

@Suite struct AgentToolTests {
    private func task(_ kind: String, _ id: String, owner: String = "a", status: String = "working", resource: String? = "1", at: String, url: String? = nil) throws -> NasTask {
        let active = url.map { #","active_url":"\#($0)""# } ?? ""
        let hold = kind == "browser" ? #""tab":\#(resource.map { "\"t-\($0)\"" } ?? "null")"# : #""resource":\#(resource.map { "\"\($0)\"" } ?? "null")"#
        let json = #"{"task":"task/\#(kind)/\#(id)","kind":"\#(kind)","owner":"\#(owner)","purpose":"p","status":"\#(status)",\#(hold),"state":"s","last_activity":"\#(at)"\#(active)}"#
        return try ServiceJSON.decoder.decode(NasTask.self, from: Data(json.utf8))
    }

    @Test func readsTheActivePageAddressFromTheTask() throws {
        #expect(try task("browser", "1", at: "2026-11-09T10:00:00Z", url: "https://example.com/a").activeUrl == "https://example.com/a")
        #expect(try task("browser", "1", at: "2026-11-09T10:00:00Z").activeUrl == nil)
    }

    @Test func showsOnlyTheAddressWithoutItsSchemeOrALoneTrailingSlash() {
        #expect(BrowserWindow.pageAddress("https://canvas.example.edu/") == "canvas.example.edu")
        #expect(BrowserWindow.pageAddress("HTTP://a.dev/x/y") == "a.dev/x/y")
        #expect(BrowserWindow.pageAddress("https://a.dev//") == "a.dev/")
        #expect(BrowserWindow.pageAddress(nil) == "")
    }

    @Test func anAgentsToolsAreItsOwnWorkingAndIdleTasksNewestFirst() throws {
        let tools = AgentTool.of([
            try task("browser", "old", at: "2026-11-09T09:00:00Z"),
            try task("terminal", "idle", status: "idle", resource: "t1", at: "2026-11-09T11:00:00Z"),
            try task("browser", "asking", status: "asking", at: "2026-11-09T10:00:00Z"),
            try task("browser", "paused", status: "paused", at: "2026-11-09T08:00:00Z"),
            try task("browser", "asleep", status: "asleep", resource: nil, at: "2026-11-09T12:00:00Z"),
            try task("terminal", "stopped", status: "stopped", at: "2026-11-09T12:00:00Z"),
            try task("terminal", "theirs", owner: "b", at: "2026-11-09T12:00:00Z"),
        ], agent: "a")
        #expect(tools.map(\.id) == ["task/terminal/idle", "task/browser/asking", "task/browser/old", "task/browser/paused"])
        #expect(tools.map(\.active) == [false, true, true, true])
    }

    @Test func aToolSaysItsStateAndWhereItIs() throws {
        let now = try Date("2026-11-09T10:23:00Z", strategy: .iso8601)
        #expect(AgentTool(task: try task("browser", "1", at: "2026-11-09T10:00:00Z", url: "https://www.chase.com/personal")).place == "chase.com")
        #expect(AgentTool(task: try task("terminal", "t4", at: "2026-11-09T10:00:00Z")).place == "terminal/t4")
        #expect(AgentTool(task: try task("browser", "1", at: "2026-11-09T10:00:00Z")).state(now: now) == "working")
        #expect(AgentTool(task: try task("terminal", "1", status: "idle", at: "2026-11-09T10:00:00Z")).state(now: now) == "idle · 23m")
        #expect(AgentTool(task: try task("browser", "1", status: "asking", at: "2026-11-09T10:00:00Z")).state(now: now) == "waiting on its agent")
        #expect(AgentTool(task: try task("browser", "1", status: "paused", at: "2026-11-09T10:00:00Z")).state(now: now) == "paused")
    }

    @Test func aFaceStacksFourIconsAndCountsTheRestButShowsFiveWhole() throws {
        let tools = try (0..<7).map { AgentTool(task: try task("browser", "\($0)", at: "2026-11-09T10:0\($0):00Z")) }
        #expect(AgentTool.stack(Array(tools.prefix(3))).shown.count == 3)
        #expect(AgentTool.stack(Array(tools.prefix(3))).more == 0)
        #expect(AgentTool.stack(Array(tools.prefix(5))).shown.count == 5)
        #expect(AgentTool.stack(Array(tools.prefix(5))).more == 0)
        #expect(AgentTool.stack(tools).shown.count == 4)
        #expect(AgentTool.stack(tools).more == 3)
    }

    @Test func aListIsNamedForWhatItHolds() throws {
        let tab = AgentTool(task: try task("browser", "1", at: "2026-11-09T10:00:00Z")), terminal = AgentTool(task: try task("terminal", "2", at: "2026-11-09T10:00:00Z"))
        #expect(AgentTool.title([tab, terminal]) == "Tabs and terminals")
        #expect(AgentTool.title([tab]) == "Tabs")
        #expect(AgentTool.title([terminal]) == "Terminals")
        #expect(AgentTool.spoken([tab]) == "1 tab")
        #expect(AgentTool.spoken([tab, tab, terminal]) == "3 tabs and terminals")
    }
}
