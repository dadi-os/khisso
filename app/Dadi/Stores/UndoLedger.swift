import SwiftUI
import UIKit

/// UndoLedger is the app's one record of what the owner can take back: each reversible action (a task checked off, an
/// attendance answer, lights switched, a star) is recorded here under a key with its name, its real inverse and the action
/// again. It registers them with the window's undo manager, so a shake offers "Undo Check Off" (and Redo after) by the
/// system's own alert, and a text field keeps its own undo while it is edited. `revert` takes the last record under a key back
/// now. Only actions with a truthful inverse are recorded: nothing sent to an
/// agent or stopped, and no delete but a browser tab's, which can be made again. The inverse runs through the same store path as the action, so its failure shows where the
/// action's would.
@MainActor
@Observable
final class UndoLedger {
    /// One record on the undo manager's stack. The manager calls `fire` by selector: its Swift closure API cannot register
    /// from inside an undo (it miscasts the manager's own group marks), and an undo registers its redo.
    private final class Entry: NSObject, @unchecked Sendable {
        let name: String
        let undo: @MainActor () -> Void
        let redo: @MainActor () -> Void
        weak var ledger: UndoLedger?

        init(name: String, undo: @escaping @MainActor () -> Void, redo: @escaping @MainActor () -> Void, ledger: UndoLedger) {
            (self.name, self.undo, self.redo, self.ledger) = (name, undo, redo, ledger)
        }

        /// Runs the inverse, after putting its counterpart on the other stack.
        @objc func fire(_ sender: Any?) {
            MainActor.assumeIsolated {
                ledger?.fired(self)
                undo()
            }
        }
    }

    @ObservationIgnored private let manager: @MainActor () -> UndoManager?
    @ObservationIgnored private var entries: [String: Entry] = [:]
    /// Every entry on the manager's stacks: the manager does not keep its targets alive, so the ledger does.
    @ObservationIgnored private var held: [Entry] = []
    /// How many entries are kept alive, and so how far back a shake can step.
    static let depth = 24

    /// - Parameter manager: the undo manager the shake reads; the key window's unless a test passes its own.
    init(manager: @escaping @MainActor () -> UndoManager? = UndoLedger.windowManager) {
        self.manager = manager
    }

    /// The undo manager of the app's key window, which the system's shake alert reads through the ``ShakeAnchor``.
    static func windowManager() -> UndoManager? {
        ShakeAnchor.settle()
        return UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first?.undoManager
    }

    /// Records an action just done: `name` as the alert words it ("Check Off" reads "Undo Check Off"), `undo` its inverse and
    /// `redo` the action again. Neither closure may record. `key` names the thing acted on, for `revert`. Nothing is ever
    /// taken off the stack: taking a tick back by hand is one more action, so the history a shake steps through stays true.
    func record(key: String, name: String, undo: @escaping @MainActor () -> Void, redo: @escaping @MainActor () -> Void) {
        guard let manager = manager() else { return }
        let entry = Entry(name: name, undo: undo, redo: redo, ledger: self)
        entries[key] = entry
        register(entry, with: manager)
    }

    /// Takes back the last action recorded under `key` now, and records that as an action of its
    /// own named `name` ("Take Back"), which a shake can undo in turn. False when nothing is recorded under `key`.
    @discardableResult
    func revert(_ key: String, as name: String) -> Bool {
        guard let entry = entries[key] else { return false }
        entry.undo()
        record(key: key, name: name, undo: entry.redo, redo: entry.undo)
        return true
    }

    /// Puts `entry` on the manager's stack.
    private func register(_ entry: Entry, with manager: UndoManager) {
        manager.levelsOfUndo = Self.depth
        held.append(entry)
        if held.count > 4 * Self.depth { held.removeFirst(held.count - 4 * Self.depth) }
        manager.registerUndo(withTarget: entry, selector: #selector(Entry.fire(_:)), object: nil)
        manager.setActionName(entry.name)
    }

    /// `entry` is being undone (or redone): its counterpart, the two actions swapped, goes on the other stack.
    private func fired(_ entry: Entry) {
        guard let manager = manager() else { return }
        register(Entry(name: entry.name, undo: entry.redo, redo: entry.undo, ledger: self), with: manager)
    }
}
