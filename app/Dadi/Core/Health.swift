import Foundation
import Observation

/// The warning lights beside a page's title: what is wrong with dadi itself right now (a dropped stream, notifications off),
/// lit while it is wrong and put out when it recovers, as on Thaali. Not a list of things to do, and never the outcome of a
/// tap. It also carries the brief word said there when an action leaves nothing on screen to show it ("Copied").
@MainActor
@Observable
final class Health {
    /// The app's one set of lights, which the page titles read.
    static let shared = Health()

    /// One lit warning.
    struct Warning: Identifiable, Equatable {
        /// What is wrong; setting the same key again updates the light in place.
        let key: String
        let symbol: String
        /// A few words naming it.
        let label: String
        /// The sentence its popover shows.
        let detail: String
        var id: String { key }
    }

    /// The prefix of a dropped stream's key.
    static let streams = "stream:"
    /// How long `note` stays up.
    static let noteTime = Duration.seconds(2)

    private(set) var warnings: [Warning] = []
    /// The brief word beside the title, while there is one.
    private(set) var note: String?
    /// Whether dadi is reachable. While it is not, the pages already say so, and the streams' lights add nothing.
    var online = true

    @ObservationIgnored private var fading: Task<Void, Never>?

    /// The lights to show.
    var lit: [Warning] { online ? warnings : warnings.filter { !$0.key.hasPrefix(Self.streams) } }

    /// Lights a warning, or updates the one already lit under its key.
    func set(_ warning: Warning) {
        if let at = warnings.firstIndex(where: { $0.key == warning.key }) {
            if warnings[at] != warning { warnings[at] = warning }
        } else {
            warnings.append(warning)
        }
    }

    /// Puts a warning out.
    func clear(_ key: String) {
        if warnings.contains(where: { $0.key == key }) { warnings.removeAll { $0.key == key } }
    }

    /// Puts every light out, as forgetting the device does.
    func reset() {
        warnings = []
        note = nil
    }

    /// Says `text` beside the title for a moment.
    func say(_ text: String) {
        note = text
        fading?.cancel()
        fading = Task { [weak self] in
            do { try await Task.sleep(for: Self.noteTime) } catch { return }
            self?.note = nil
        }
    }
}
