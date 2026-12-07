import FileProvider
import Foundation
import os

/// The one File Provider domain, dadi, that shows the box in the Files app. The app adds it when this device has joined and
/// removes it when the device is forgotten; the extension serves it.
enum FilesDomain {
    private static let log = Logger(subsystem: "com.dadi.khisso", category: "files")

    private static let identifier = NSFileProviderDomainIdentifier(rawValue: "dadi")

    /// Adds the domain unless it is already there. Failures are logged, never thrown: the box is still reachable from the app,
    /// and the next launch adds it again.
    static func add() async {
        do {
            if try await NSFileProviderManager.domains().contains(where: { $0.identifier == identifier }) { return }
            try await NSFileProviderManager.add(NSFileProviderDomain(identifier: identifier, displayName: "dadi"))
            log.notice("code=files_domain_added")
        } catch {
            log.error("code=files_domain_not_added \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Removes the domain, as forgetting this device does.
    static func remove() async {
        do {
            for domain in try await NSFileProviderManager.domains() where domain.identifier == identifier {
                try await NSFileProviderManager.remove(domain)
                log.notice("code=files_domain_removed")
            }
        } catch {
            log.error("code=files_domain_not_removed \(error.localizedDescription, privacy: .public)")
        }
    }
}
