import FileProvider
import UniformTypeIdentifiers

/// An entry of the box as the system sees an item. The six folders of the home are fixed: they can be opened and filled but not
/// renamed, moved or deleted, and the home itself only lists them.
final class ProviderItem: NSObject, NSFileProviderItem, @unchecked Sendable {
    let entry: ProviderEntry

    init(_ entry: ProviderEntry) {
        self.entry = entry
    }

    var itemIdentifier: NSFileProviderItemIdentifier { ProviderIdentity.identifier(for: entry.path) }

    var parentItemIdentifier: NSFileProviderItemIdentifier { ProviderIdentity.identifier(for: ProviderIdentity.parent(of: entry.path)) }

    var filename: String { entry.name }

    var contentType: UTType {
        entry.kind == .folder ? .folder : (UTType(filenameExtension: (entry.name as NSString).pathExtension) ?? .data)
    }

    var capabilities: NSFileProviderItemCapabilities {
        if entry.path == FileLink.home { return [.allowsReading, .allowsContentEnumerating] }
        let fixed = ProviderIdentity.parent(of: entry.path) == FileLink.home
        let changes: NSFileProviderItemCapabilities = fixed ? [] : [.allowsRenaming, .allowsReparenting, .allowsDeleting]
        switch entry.kind {
        case .folder: return changes.union([.allowsReading, .allowsContentEnumerating, .allowsAddingSubItems])
        case .file: return changes.union([.allowsReading, .allowsWriting])
        }
    }

    var documentSize: NSNumber? { entry.kind == .file ? NSNumber(value: entry.size) : nil }

    var contentModificationDate: Date? { entry.path == FileLink.home ? nil : Date(timeIntervalSince1970: Double(entry.modified) / 1000) }

    var itemVersion: NSFileProviderItemVersion {
        NSFileProviderItemVersion(contentVersion: ProviderIdentity.contentVersion(of: entry), metadataVersion: ProviderIdentity.metadataVersion(of: entry))
    }
}
