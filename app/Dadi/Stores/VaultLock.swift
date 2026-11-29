import LocalAuthentication
import Observation

/// Asks for Face ID or Touch ID before a secret leaves Chaavi; a success holds
/// for five minutes.
@MainActor
@Observable
final class VaultLock {
    private var until: Date?

    /// Whether a secret can leave without asking.
    var isOpen: Bool {
        guard let until else { return false }
        return until > .now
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
        until = .now.addingTimeInterval(300)
    }
}
