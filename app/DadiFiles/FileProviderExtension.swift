import FileProvider
import Foundation

/// The box in the Files app. The system asks for items, contents and changes by identifier; each call is answered from Nas by
/// `ProviderBox`, and a failure is handed back as the File Provider error that fits it. Files download when opened, not before.
final class FileProviderExtension: NSObject, NSFileProviderReplicatedExtension, @unchecked Sendable {
    private let box: ProviderBox

    required init(domain: NSFileProviderDomain) {
        box = ProviderBox(domain: domain)
        super.init()
        box.startWatching()
    }

    func invalidate() {
        box.stopWatching()
    }

    /// Runs `work` as a task the returned progress can cancel.
    private func run(_ progress: Progress = Progress(totalUnitCount: 1), _ work: @escaping @Sendable (Progress) async -> Void) -> Progress {
        let task = Task {
            await work(progress)
            progress.completedUnitCount = progress.totalUnitCount
        }
        progress.cancellationHandler = { task.cancel() }
        return progress
    }

    func item(for identifier: NSFileProviderItemIdentifier, request: NSFileProviderRequest, completionHandler: @escaping (NSFileProviderItem?, Error?) -> Void) -> Progress {
        let done = Unchecked(completionHandler)
        return run { _ in
            guard let path = ProviderIdentity.path(of: identifier) else { return done.value(nil, NSFileProviderError(.noSuchItem)) }
            do {
                done.value(ProviderItem(try await self.box.entry(at: path)), nil)
            } catch {
                done.value(nil, self.box.failed("item", path, error))
            }
        }
    }

    func fetchContents(for itemIdentifier: NSFileProviderItemIdentifier, version requestedVersion: NSFileProviderItemVersion?, request: NSFileProviderRequest, completionHandler: @escaping (URL?, NSFileProviderItem?, Error?) -> Void) -> Progress {
        let done = Unchecked(completionHandler)
        return run { progress in
            guard let path = ProviderIdentity.path(of: itemIdentifier) else { return done.value(nil, nil, NSFileProviderError(.noSuchItem)) }
            do {
                let fetched = try await self.box.fetch(path, progress: progress)
                done.value(fetched.url, ProviderItem(fetched.entry), nil)
            } catch {
                done.value(nil, nil, self.box.failed("fetch", path, error))
            }
        }
    }

    func createItem(basedOn itemTemplate: NSFileProviderItem, fields: NSFileProviderItemFields, contents url: URL?, options: NSFileProviderCreateItemOptions = [], request: NSFileProviderRequest, completionHandler: @escaping (NSFileProviderItem?, NSFileProviderItemFields, Bool, Error?) -> Void) -> Progress {
        let done = Unchecked(completionHandler)
        let name = itemTemplate.filename
        let folder = itemTemplate.contentType == .folder
        let parent = ProviderIdentity.path(of: itemTemplate.parentItemIdentifier)
        let mayExist = options.contains(.mayAlreadyExist)
        return run { _ in
            guard let parent else { return done.value(nil, [], false, NSFileProviderError(.noSuchItem)) }
            do {
                let made = try await self.box.create(name: name, in: parent, folder: folder, contents: url, mayAlreadyExist: mayExist)
                done.value(ProviderItem(made), [], false, nil)
            } catch {
                done.value(nil, [], false, self.box.failed("create", parent + "/" + name, error))
            }
        }
    }

    func modifyItem(_ item: NSFileProviderItem, baseVersion version: NSFileProviderItemVersion, changedFields: NSFileProviderItemFields, contents newContents: URL?, options: NSFileProviderModifyItemOptions = [], request: NSFileProviderRequest, completionHandler: @escaping (NSFileProviderItem?, NSFileProviderItemFields, Bool, Error?) -> Void) -> Progress {
        let done = Unchecked(completionHandler)
        let path = ProviderIdentity.path(of: item.itemIdentifier)
        let parent = ProviderIdentity.path(of: item.parentItemIdentifier)
        let name = item.filename
        let contents = changedFields.contains(.contents) ? newContents : nil
        let base = changedFields.contains(.contents) ? version.contentVersion : nil
        return run { _ in
            guard let path, let parent else { return done.value(nil, [], false, NSFileProviderError(.noSuchItem)) }
            do {
                let made = try await self.box.modify(path, name: name, in: parent, contents: contents, base: base)
                done.value(ProviderItem(made), [], false, nil)
            } catch {
                done.value(nil, [], false, self.box.failed("modify", path, error))
            }
        }
    }

    func deleteItem(identifier: NSFileProviderItemIdentifier, baseVersion version: NSFileProviderItemVersion, options: NSFileProviderDeleteItemOptions = [], request: NSFileProviderRequest, completionHandler: @escaping (Error?) -> Void) -> Progress {
        let done = Unchecked(completionHandler)
        let base = version.contentVersion
        return run { _ in
            guard let path = ProviderIdentity.path(of: identifier) else { return done.value(NSFileProviderError(.noSuchItem)) }
            do {
                try await self.box.delete(path, base: base)
                done.value(nil)
            } catch {
                done.value(self.box.failed("delete", path, error))
            }
        }
    }

    func enumerator(for containerItemIdentifier: NSFileProviderItemIdentifier, request: NSFileProviderRequest) throws -> NSFileProviderEnumerator {
        if containerItemIdentifier == .workingSet { return WorkingSetEnumerator(box: box) }
        guard let path = ProviderIdentity.path(of: containerItemIdentifier) else { throw NSFileProviderError(.noSuchItem) }
        return FolderEnumerator(path: path, box: box)
    }
}
