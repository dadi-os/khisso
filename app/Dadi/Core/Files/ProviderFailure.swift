import FileProvider
import Foundation

/// How a failed call to Nas reaches the system: as the File Provider error that makes it do the right thing, and the stable
/// code the extension logs.
enum ProviderFailure {
    /// What the system is told, and the code logged for `error`.
    struct Outcome: Equatable {
        let code: NSFileProviderError.Code
        let log: String
    }

    /// The transport failures that mean dadi is not reachable: the device VPN is down or the box is off.
    private static let unreachable: Set<URLError.Code> = [
        .notConnectedToInternet, .cannotConnectToHost, .cannotFindHost, .dnsLookupFailed, .networkConnectionLost,
        .timedOut, .secureConnectionFailed, .internationalRoamingOff, .dataNotAllowed,
    ]

    /// The outcome for `error`. An unreachable box is `serverUnreachable`, which the system retries by itself once the VPN is
    /// back; a missing path is `noSuchItem`; a taken name is `filenameCollision`; anything Nas refuses is `cannotSynchronize`.
    static func outcome(for error: Error) -> Outcome {
        if let failure = error as? NSFileProviderError { return Outcome(code: failure.code, log: "files_rejected") }
        if let failure = error as? ServiceError {
            switch (failure.status, failure.type) {
            case (404, _), (_, "not_found"): return Outcome(code: .noSuchItem, log: "files_not_found")
            case (409, _), (_, "conflict"): return Outcome(code: .filenameCollision, log: "files_name_taken")
            case (403, _), (_, "forbidden"): return Outcome(code: .cannotSynchronize, log: "files_forbidden")
            case (413, _), (_, "payload_too_large"): return Outcome(code: .cannotSynchronize, log: "files_too_large")
            case (500..., _): return Outcome(code: .serverUnreachable, log: "files_box_failed")
            default: return Outcome(code: .cannotSynchronize, log: "files_refused")
            }
        }
        if let failure = error as? URLError, unreachable.contains(failure.code) {
            return Outcome(code: .serverUnreachable, log: "files_unreachable")
        }
        return Outcome(code: .cannotSynchronize, log: "files_failed")
    }

    /// The error to hand the system for `error`; a cancelled call stays a cancellation.
    static func error(for error: Error) -> Error {
        if error is CancellationError || (error as? URLError)?.code == .cancelled { return CocoaError(.userCancelled) }
        if error is NSFileProviderError { return error }
        return NSFileProviderError(outcome(for: error).code)
    }

    /// Whether a folder listing failed because the folder is gone or is no longer a folder.
    static func isGone(_ error: Error) -> Bool {
        guard let failure = error as? ServiceError else { return false }
        return failure.status == 404 || failure.type == "invalid_request"
    }
}
