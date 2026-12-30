import Foundation

/// A vault item from GET /v1/items. It never carries a secret; reveals return
/// one at a time.
struct ChaaviItem: Decodable, Sendable, Hashable, Identifiable {
    /// A login website.
    struct Uri: Decodable, Sendable, Hashable {
        let uri: String
    }

    /// Login fields that are not secret, and which secrets it holds.
    struct Login: Decodable, Sendable, Hashable {
        let username: String?
        let uris: [Uri]
        let hasPassword: Bool
        let hasTotp: Bool
        /// The passkeys it holds, without key material; absent from a Chaavi that predates them.
        var passkeys: [Passkey]? = nil
    }

    /// A passkey a login holds, as listed: which site and which account. Its key and credential come from `ChaaviPasskey`.
    struct Passkey: Decodable, Sendable, Hashable {
        /// The credential id, standard base64; a public identifier, listed so AutoFill's identities need no read of the key.
        let credentialId: String
        let rpId: String
        let userName: String?
    }

    /// The non-secret fields of a card, bank account, identity, license, passport or SSH key as listed, and which of its
    /// secrets it holds. Chaavi lists the type's fields under the type's name; a secret is only ever a `has...` flag.
    struct Detail: Decodable, Sendable, Hashable {
        private enum Scalar: Decodable {
            case text(String)
            case flag(Bool)
            case other

            init(from decoder: Decoder) throws {
                let value = try decoder.singleValueContainer()
                if let text = try? value.decode(String.self) {
                    self = .text(text)
                } else if let flag = try? value.decode(Bool.self) {
                    self = .flag(flag)
                } else {
                    self = .other
                }
            }
        }

        private let texts: [String: String]
        private let flags: Set<String>

        init(from decoder: Decoder) throws {
            let raw = try decoder.singleValueContainer().decode([String: Scalar].self)
            var texts: [String: String] = [:]
            var flags: Set<String> = []
            for (key, value) in raw {
                switch value {
                case .text(let text) where !text.isEmpty: texts[key] = text
                case .flag(true): flags.insert(key)
                default: break
                }
            }
            self.texts = texts
            self.flags = flags
        }

        /// A detail with these values, for tests and previews.
        init(texts: [String: String] = [:], flags: Set<String> = []) {
            self.texts = texts
            self.flags = flags
        }

        /// The non-empty text field `key`, e.g. "brand".
        func text(_ key: String) -> String? { texts[key] }

        /// Whether the vault holds the secret `field` ("number" reads `hasNumber`).
        func has(_ field: String) -> Bool { flags.contains("has" + field.prefix(1).uppercased() + field.dropFirst()) }
    }

    /// The last time an item's secret was used: when, by whom (the caller's `X-Dadi-Actor`, nil when it sent none) and how
    /// (reveal, totp, login, card, passkey, secret, autofill or copy).
    struct LastUsed: Decodable, Sendable, Hashable {
        let at: Date
        let by: String?
        let how: String

        init(at: Date, by: String? = nil, how: String = "reveal") {
            self.at = at
            self.by = by
            self.how = how
        }

        /// Who used it, as a name: "Browser helper", "Terminal helper", "Thaali", "Khisso", "Khisso AutoFill" (its own fill
        /// from the credential list or QuickType); "Unknown" when the caller did not say.
        var actor: String {
            guard let by else { return "Unknown" }
            if by == "khisso", how == "autofill" { return "Khisso AutoFill" }
            switch by.split(separator: ":").first.map(String.init) ?? by {
            case "browser-helper": return "Browser helper"
            case "terminal-helper": return "Terminal helper"
            case "thaali": return "Thaali"
            case "khisso": return "Khisso"
            case "khisso-autofill": return "Khisso AutoFill"
            default: return by
            }
        }

        /// What the use did, in a word or two: "signed in", "one-time code", "copied".
        var action: String {
            switch how {
            case "reveal": "revealed"
            case "totp": "one-time code"
            case "login": "signed in"
            case "card": "card filled"
            case "passkey": "passkey"
            case "secret": "secret read"
            case "autofill": "filled"
            case "copy": "copied"
            default: how
            }
        }
    }

    let id: String
    let name: String
    let favorite: Bool
    /// The folder it is filed in; nil for none.
    let folderId: String?
    /// login, note, card, identity, sshKey, bankAccount, driversLicense or passport.
    let type: String
    let login: Login?
    /// The type's own fields when it is not a login or a note.
    let detail: Detail?
    /// Whether the item carries notes (which is what a secure note is).
    let hasNotes: Bool
    /// When the item was last changed.
    let revisionDate: Date?
    /// The last use of its secret; nil when it has never been used (or Chaavi predates the record).
    let lastUsed: LastUsed?

    private struct Key: CodingKey {
        let stringValue: String
        var intValue: Int? { nil }
        init(_ name: String) { stringValue = name }
        init?(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }

    init(id: String, name: String, favorite: Bool = false, folderId: String? = nil, type: String = "login", login: Login? = nil, detail: Detail? = nil, hasNotes: Bool = false, revisionDate: Date? = nil, lastUsed: LastUsed? = nil) {
        self.id = id
        self.name = name
        self.favorite = favorite
        self.folderId = folderId
        self.type = type
        self.login = login
        self.detail = detail
        self.hasNotes = hasNotes
        self.revisionDate = revisionDate
        self.lastUsed = lastUsed
    }

    init(from decoder: Decoder) throws {
        let item = try decoder.container(keyedBy: Key.self)
        id = try item.decode(String.self, forKey: Key("id"))
        name = try item.decode(String.self, forKey: Key("name"))
        favorite = try item.decode(Bool.self, forKey: Key("favorite"))
        folderId = try item.decodeIfPresent(String.self, forKey: Key("folderId"))
        type = try item.decode(String.self, forKey: Key("type"))
        login = try item.decodeIfPresent(Login.self, forKey: Key("login"))
        detail = type == "login" ? nil : try item.decodeIfPresent(Detail.self, forKey: Key(type))
        hasNotes = try item.decodeIfPresent(Bool.self, forKey: Key("hasNotes")) ?? false
        revisionDate = try item.decodeIfPresent(Date.self, forKey: Key("revisionDate"))
        lastUsed = try item.decodeIfPresent(LastUsed.self, forKey: Key("lastUsed"))
    }

    /// Every type Chaavi stores (`ItemType::ALL`), in the order Thaali's folder pane lists them.
    static let types = ["login", "card", "bankAccount", "identity", "note", "sshKey", "driversLicense", "passport"]

    /// How a vault item type reads: "Login", "Secure note", "Bank account".
    static func kindName(_ type: String) -> String {
        switch type {
        case "login": "Login"
        case "note": "Secure note"
        case "card": "Card"
        case "identity": "Identity"
        case "sshKey": "SSH key"
        case "bankAccount": "Bank account"
        case "driversLicense": "Driver\u{2019}s license"
        case "passport": "Passport"
        default: "Item"
        }
    }

    /// How a type reads for a group of them: "Logins", "Bank accounts", "Licenses".
    static func kindPlural(_ type: String) -> String {
        switch type {
        case "login": "Logins"
        case "note": "Secure notes"
        case "card": "Cards"
        case "identity": "Identities"
        case "sshKey": "SSH keys"
        case "bankAccount": "Bank accounts"
        case "driversLicense": "Licenses"
        case "passport": "Passports"
        default: "Items"
        }
    }

    /// The first website's host, for matching and showing.
    var host: String? {
        guard let raw = login?.uris.first?.uri else { return nil }
        let withScheme = raw.contains("://") ? raw : "https://\(raw)"
        return URL(string: withScheme)?.host()
    }
}

extension ChaaviItem {
    /// The one metadata line a list row shows under the name, never a secret and never the type's name (the icon says that):
    /// a login's username, else its site; a card's brand and expiry; a bank account's bank and kind; an identity's email or
    /// phone; an SSH key's fingerprint; a license's or passport's state or country and expiry. Whatever the vault does not
    /// carry for the type (a note carries nothing) falls back to when the item was last updated.
    func summary(now: Date = .now) -> String? {
        let detail = detail
        let line: String?
        switch type {
        case "login":
            line = login?.username ?? host
        case "card":
            let expiry = [detail?.text("expMonth"), detail?.text("expYear").map { String($0.suffix(2)) }].compactMap { $0 }.joined(separator: "/")
            line = Self.joined([detail?.text("brand"), expiry.isEmpty ? nil : expiry])
        case "bankAccount":
            line = Self.joined([detail?.text("bankName"), detail?.text("accountType")])
        case "identity":
            line = detail?.text("email") ?? detail?.text("phone")
        case "sshKey":
            line = detail?.text("keyFingerprint")
        case "driversLicense":
            line = Self.joined([detail?.text("issuingState"), detail?.text("expirationDate").map { "expires \($0)" }])
        case "passport":
            line = Self.joined([detail?.text("issuingCountry"), detail?.text("expirationDate").map { "expires \($0)" }])
        default:
            line = nil
        }
        return line ?? updated(now: now).map { "Updated \($0)" }
    }

    /// When the item was last changed as a short date: "Nov 2", with the year when it is not this one.
    func updated(now: Date = .now) -> String? {
        guard let revisionDate else { return nil }
        let sameYear = Calendar.current.isDate(revisionDate, equalTo: now, toGranularity: .year)
        return revisionDate.formatted(sameYear ? .dateTime.month(.abbreviated).day() : .dateTime.month(.abbreviated).day().year())
    }

    private static func joined(_ parts: [String?]) -> String? {
        let kept = parts.compactMap { $0 }
        return kept.isEmpty ? nil : kept.joined(separator: " \u{B7} ")
    }
}

/// A vault folder from GET /v1/folders. A slash in its name nests it, so
/// "Development/films-site" sits under "Development".
struct ChaaviFolder: Decodable, Sendable, Hashable, Identifiable {
    let id: String
    let name: String
}

/// Body of POST /v1/items/:id/reveal.
struct ChaaviReveal: Encodable, Sendable {
    /// password, totp, number or code.
    let field: String
}

/// The current one-time code from POST /v1/items/:id/totp.
struct ChaaviTotp: Decodable, Sendable, Equatable {
    let code: String
    let period: Int
    let remaining: Int
}

/// Body of POST /v1/items for any type Chaavi makes: a login, a secure note, or a card, identity, bank account, driver's
/// license, passport or SSH key, whose own fields go out as an object under the type's name (`"card": {...}`). Chaavi's
/// keys are camelCase, so it goes out verbatim; fields left nil or empty are not sent.
struct ChaaviNewItem: Encodable, Sendable, Equatable {
    /// A login's website, as Chaavi takes it.
    struct Uri: Encodable, Sendable, Equatable {
        let uri: String
    }

    /// What a login holds.
    struct Login: Encodable, Sendable, Equatable {
        var username: String?
        var password: String?
        /// The one-time-code key: an `otpauth://` URI or its base32 secret.
        var totp: String?
        var uris: [Uri]?
    }

    /// The type's name: login, note, card, identity, bankAccount, driversLicense, passport or sshKey.
    let type: String
    let name: String
    var folderId: String?
    var favorite: Bool?
    var notes: String?
    var login: Login?
    /// The own fields of a card, identity, bank account, license, passport or SSH key, by Chaavi's key.
    var fields: [String: String] = [:]

    private struct Key: CodingKey {
        let stringValue: String
        var intValue: Int? { nil }
        init(_ name: String) { stringValue = name }
        init?(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: Key.self)
        try container.encode(type, forKey: Key("type"))
        try container.encode(name, forKey: Key("name"))
        try container.encodeIfPresent(folderId, forKey: Key("folderId"))
        try container.encodeIfPresent(favorite, forKey: Key("favorite"))
        try container.encodeIfPresent(notes, forKey: Key("notes"))
        try container.encodeIfPresent(login, forKey: Key("login"))
        let kept = fields.filter { !$0.value.isEmpty }
        if !kept.isEmpty, type != "login", type != "note" { try container.encode(kept, forKey: Key(type)) }
    }
}

/// Body of PATCH /v1/items/:id that stars or unstars an item.
struct ChaaviFavorite: Encodable, Sendable {
    let favorite: Bool
}

/// Body of POST /v1/generate: how long a password to make and whether it has symbols.
struct ChaaviGenerate: Encodable, Sendable {
    let length: Int
    let special: Bool
}

/// An empty request body.
struct EmptyBody: Encodable, Sendable {}
