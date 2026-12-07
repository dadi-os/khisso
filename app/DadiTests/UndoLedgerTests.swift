import Foundation
import Testing
@testable import Khisso

/// The undo ledger over an undo manager of the test's own: what a shake offers, in what words, and what it runs.
@MainActor
@Suite struct UndoLedgerTests {
    private let manager: UndoManager
    private let ledger: UndoLedger

    init() {
        let manager = UndoManager()
        self.manager = manager
        ledger = UndoLedger { manager }
    }

    /// Records under `key` as one event of the run loop, which is what the window's undo manager groups by.
    private func record(_ key: String, _ name: String, log: Log) {
        ledger.record(key: key, name: name) { log.lines.append("undo \(key)") } redo: { log.lines.append("redo \(key)") }
        endEvent()
    }

    /// Lets the run loop turn, which closes the undo manager's group for the event.
    private func endEvent() {
        RunLoop.main.run(until: Date().addingTimeInterval(0.02))
    }

    private final class Log {
        var lines: [String] = []
    }

    @Test func nothingRecordedOffersNothing() {
        #expect(!manager.canUndo && !manager.canRedo)
        #expect(!ledger.revert("task-1", as: "Take Back"))
    }

    @Test func anActionIsNamedUndoneAndRedone() {
        let log = Log()
        record("task-1", "Check Off", log: log)
        #expect(manager.canUndo)
        #expect(manager.undoActionName == "Check Off")
        manager.undo()
        #expect(log.lines == ["undo task-1"])
        #expect(!manager.canUndo && manager.canRedo && manager.redoActionName == "Check Off")
        manager.redo()
        #expect(log.lines == ["undo task-1", "redo task-1"])
        #expect(manager.canUndo && !manager.canRedo)
        manager.undo()
        #expect(log.lines == ["undo task-1", "redo task-1", "undo task-1"])
    }

    @Test func aNoticesUndoRunsTheInverseAndIsAnActionOfItsOwn() {
        let log = Log()
        record("task-1", "Check Off", log: log)
        #expect(ledger.revert("task-1", as: "Take Back"))
        endEvent()
        #expect(log.lines == ["undo task-1"])
        #expect(manager.undoActionName == "Take Back")
        manager.undo()
        #expect(log.lines == ["undo task-1", "redo task-1"])
        #expect(manager.undoActionName == "Check Off")
    }

    @Test func theNewestActionComesFirstAndEachStepIsItsOwn() {
        let log = Log()
        record("task-1", "Check Off", log: log)
        record("ghar-a", "Turn Off", log: log)
        #expect(manager.undoActionName == "Turn Off")
        manager.undo()
        #expect(manager.undoActionName == "Check Off")
        manager.undo()
        #expect(log.lines == ["undo ghar-a", "undo task-1"])
        #expect(!manager.canUndo)
    }
}
