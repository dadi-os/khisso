import LocalAuthentication
import Observation

/// Asks for Face ID (or the device passcode, as the system falls back) before a Chaavi item opens or a secret leaves it; a
/// success holds for five minutes, so the item's own reveals and copies do not ask again.
@MainActor
@Observable
final class VaultLock {
    private var until: Date?
    private let confirm: @MainActor () async throws -> Void

    /// How long a successful confirmation holds the vault open.
    static let hold: TimeInterval = 300

    /// A lock that asks `confirm` (the device's Face ID or passcode unless a test gives its own) before it opens.
    init(confirm: @escaping @MainActor () async throws -> Void = VaultLock.confirmWithDevice) {
        self.confirm = confirm
    }

    /// Whether a secret can leave without asking.
    var isOpen: Bool {
        guard let until else { return false }
        return until > .now
    }

    /// When the hold ends; nil while the vault is locked.
    var expires: Date? {
        guard let until, until > .now else { return nil }
        return until
    }

    /// Why the vault would not open, each said its own way: the device cannot confirm anyone, the face or passcode did not
    /// match, or the owner cancelled.
    struct Refused: LocalizedError, Equatable, QuietFailure {
        /// Which of the three it was.
        enum Reason { case unavailable, failed, cancelled }
        let reason: Reason
        let message: String
        var errorDescription: String? { message }
        var isQuiet: Bool { reason == .cancelled }
    }

    /// Asks again next time.
    func lock() {
        until = nil
    }

    /// Unlocks the vault, asking for Face ID at most once while it stays open.
    func unlock() async throws {
        if let until, until > .now { return }
        try await confirm()
        until = .now.addingTimeInterval(Self.hold)
    }

    /// Asks for Face ID even while the vault is open, as opening an item does; a success holds the vault open again.
    func reconfirm() async throws {
        until = nil
        try await unlock()
    }

    /// Face ID, falling back to the device passcode as the system offers it; every failure is a `Refused`.
    static func confirmWithDevice() async throws {
        let context = LAContext()
        var problem: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &problem) else {
            throw refusal(problem ?? LAError(.passcodeNotSet))
        }
        do {
            try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Open this Chaavi item")
        } catch {
            throw refusal(error)
        }
    }

    /// What a LocalAuthentication error means for the owner.
    static func refusal(_ error: Error) -> Refused {
        switch (error as? LAError)?.code {
        case .passcodeNotSet:
            Refused(reason: .unavailable, message: "Set a passcode on this iPhone to open Chaavi items.")
        case .biometryNotAvailable, .biometryNotEnrolled, .notInteractive:
            Refused(reason: .unavailable, message: "This iPhone can't confirm it's you right now, so the item stays closed.")
        case .userCancel, .appCancel, .systemCancel, .userFallback:
            Refused(reason: .cancelled, message: "Face ID was cancelled, so the item stays closed.")
        case .authenticationFailed:
            Refused(reason: .failed, message: "Face ID didn't recognise you. Try again.")
        case .biometryLockout:
            Refused(reason: .failed, message: "Face ID is locked after too many tries. Unlock your iPhone with its passcode, then try again.")
        default:
            Refused(reason: .failed, message: "Chaavi couldn't confirm it's you: \(error.localizedDescription)")
        }
    }
}
