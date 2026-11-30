import LocalAuthentication
import Observation

/// Asks for Face ID or Touch ID before a secret leaves Chaavi; a success holds
/// for five minutes.
@MainActor
@Observable
final class VaultLock {
    private var until: Date?
    private let confirm: @MainActor () async throws -> Void

    /// How long a successful confirmation holds the vault open.
    static let hold: TimeInterval = 300

    /// A lock that asks `confirm` (the device's Face ID or Touch ID unless a test gives its own) before it opens.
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

    /// Why the vault would not open.
    struct Refused: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    /// Asks again next time.
    func lock() {
        until = nil
    }

    /// Unlocks the vault, asking for biometrics at most once while it stays open.
    func unlock() async throws {
        if let until, until > .now { return }
        try await confirm()
        until = .now.addingTimeInterval(Self.hold)
    }

    /// Face ID or Touch ID, or the device passcode when neither is set up.
    static func confirmWithDevice() async throws {
        let context = LAContext()
        var problem: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &problem) else {
            throw Refused(message: problem?.localizedDescription ?? "This device can't confirm it's you.")
        }
        do {
            try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Unlock Chaavi to see or copy secrets")
        } catch {
            throw Refused(message: error.localizedDescription)
        }
    }
}
