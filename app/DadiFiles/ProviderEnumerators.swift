import FileProvider
import Foundation
import os

/// Holds a system object that is not `Sendable` to use it from a task; each is used by one call at a time.
struct Unchecked<Value>: @unchecked Sendable {
    let value: Value

    init(_ value: Value) {
        self.value = value
    }
}

/// Lists one folder of the box, a page at a time from the listing it reads on the first page. Changes in it come through the
/// working set, so this enumerator has none of its own.
final class FolderEnumerator: NSObject, NSFileProviderEnumerator, Sendable {
    private let path: String
    private let box: ProviderBox
    private let listing = OSAllocatedUnfairLock<[ProviderEntry]>(initialState: [])

    init(path: String, box: ProviderBox) {
        self.path = path
        self.box = box
    }

    func invalidate() {}

    func enumerateItems(for observer: NSFileProviderEnumerationObserver, startingAt page: NSFileProviderPage) {
        let observer = Unchecked(observer)
        Task {
            do {
                if ProviderPaging.isFirst(page) { listing.withLock { $0 = [] } }
                let held = listing.withLock { $0 }
                let entries = try await held.isEmpty ? box.listing(of: path) : held
                listing.withLock { $0 = entries }
                let slice = ProviderPaging.slice(entries, at: page)
                observer.value.didEnumerate(slice.entries.map(ProviderItem.init))
                observer.value.finishEnumerating(upTo: slice.next)
            } catch {
                observer.value.finishEnumeratingWithError(box.failed("enumerate", path, error))
            }
        }
    }

    func enumerateChanges(for observer: NSFileProviderChangeObserver, from anchor: NSFileProviderSyncAnchor) {
        observer.finishEnumeratingChanges(upTo: anchor, moreComing: false)
    }

    func currentSyncAnchor(completionHandler: @escaping (NSFileProviderSyncAnchor?) -> Void) {
        completionHandler(nil)
    }
}

/// The working set: the folders the system has listed, and what changed in them since it last looked. The system asks for the
/// changes after an anchor; one it does not recognise is expired, and it lists again.
final class WorkingSetEnumerator: NSObject, NSFileProviderEnumerator, Sendable {
    private let box: ProviderBox

    init(box: ProviderBox) {
        self.box = box
    }

    func invalidate() {}

    func enumerateItems(for observer: NSFileProviderEnumerationObserver, startingAt page: NSFileProviderPage) {
        let observer = Unchecked(observer)
        Task {
            let slice = ProviderPaging.slice(await box.workingSet.entries, at: page)
            observer.value.didEnumerate(slice.entries.map(ProviderItem.init))
            observer.value.finishEnumerating(upTo: slice.next)
        }
    }

    func enumerateChanges(for observer: NSFileProviderChangeObserver, from anchor: NSFileProviderSyncAnchor) {
        let observer = Unchecked(observer)
        Task {
            do {
                let found = try await box.workingSet.changes(since: anchor.rawValue)
                if !found.changes.updated.isEmpty { observer.value.didUpdate(found.changes.updated.map(ProviderItem.init)) }
                if !found.changes.deleted.isEmpty { observer.value.didDeleteItems(withIdentifiers: found.changes.deleted.map(ProviderIdentity.identifier(for:))) }
                observer.value.finishEnumeratingChanges(upTo: NSFileProviderSyncAnchor(found.anchor), moreComing: false)
            } catch is ProviderWorkingSet.AnchorExpired {
                ProviderBox.log.notice("code=files_anchor_expired")
                observer.value.finishEnumeratingWithError(NSFileProviderError(.syncAnchorExpired))
            } catch {
                observer.value.finishEnumeratingWithError(box.failed("changes", nil, error))
            }
        }
    }

    func currentSyncAnchor(completionHandler: @escaping (NSFileProviderSyncAnchor?) -> Void) {
        let done = Unchecked(completionHandler)
        Task { done.value(NSFileProviderSyncAnchor(await box.workingSet.anchor)) }
    }
}
