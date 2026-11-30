/// AgentIconCatalogue maps Hath's agent icon keys (catalogue version 1, `GET /icons`, `src/agent-icon.ts`) to SF Symbols:
/// the one table, which `AgentIconCatalogueTests` checks against the checked-in copy of the catalogue so a key cannot go
/// unmapped. Keys are only ever added in Hath, and reach this table before Hath serves them.
enum AgentIconCatalogue {
    /// The catalogue version this table covers.
    static let version = 1

    /// The symbol drawn for a key the table does not know, which the test forbids; a dashed square, so a gap shows.
    static let unknown = "square.dashed"

    /// The SF Symbol for `key`.
    static func symbol(_ key: String) -> String { map[key] ?? unknown }

    /// Every catalogue key with its symbol.
    static let map: [String: String] = [
        // work
        "briefcase": "briefcase.fill", "building": "building.2.fill", "handshake": "person.2.wave.2.fill", "chart": "chart.bar.fill",
        "target": "target", "trophy": "trophy.fill", "megaphone": "megaphone.fill",
        // study
        "graduation-cap": "graduationcap.fill", "book": "book.fill", "notebook": "text.book.closed.fill", "flask": "flask.fill",
        "calculator": "function", "globe": "globe.americas.fill", "music": "music.note", "palette": "paintpalette.fill", "leaf": "leaf.fill",
        // money
        "dollar": "dollarsign", "wallet": "wallet.bifold.fill", "credit-card": "creditcard.fill", "bank": "building.columns.fill",
        // health
        "heart": "heart.fill", "heart-pulse": "waveform.path.ecg", "pill": "pills.fill", "dumbbell": "dumbbell.fill",
        "stethoscope": "stethoscope", "brain": "brain.head.profile", "bed": "bed.double.fill", "fork-knife": "fork.knife",
        // home
        "house": "house.fill", "lightbulb": "lightbulb.fill", "key": "key.fill", "lock": "lock.fill", "shield": "shield.fill",
        "wrench": "wrench.adjustable.fill", "gear": "gearshape.fill", "cart": "cart.fill", "gift": "gift.fill",
        // time and talk
        "calendar": "calendar", "clock": "clock.fill", "envelope": "envelope.fill", "chat": "bubble.left.and.bubble.right.fill",
        "phone": "phone.fill", "camera": "camera.fill", "film": "film.fill", "gamepad": "gamecontroller.fill",
        // travel
        "plane": "airplane", "car": "car.fill", "map": "map.fill", "suitcase": "suitcase.fill", "compass": "safari.fill",
        // tech
        "code": "chevron.left.forwardslash.chevron.right", "terminal": "terminal.fill", "server": "server.rack", "database": "cylinder.split.1x2.fill",
        "rocket": "paperplane.fill", "bug": "ladybug.fill", "puzzle": "puzzlepiece.fill", "cloud": "cloud.fill", "sparkles": "sparkles",
        // people and things
        "person": "person.fill", "people": "person.2.fill", "star": "star.fill", "flag": "flag.fill", "folder": "folder.fill",
        "document": "doc.text.fill", "magnifier": "magnifyingglass", "checklist": "checklist", "inbox": "tray.fill", "paw": "pawprint.fill",
        "sun": "sun.max.fill", "flame": "flame.fill", "bolt": "bolt.fill", "scale": "scalemass.fill",
    ]
}
