import Foundation

/// One value of a vault item that can be copied: a secret Chaavi reveals on request (a password, a card number, a private
/// key), the current one-time code, or a plain field the list already carries (a username). Secrets need Face ID first;
/// plain fields do not.
struct ChaaviCopyField: Identifiable, Hashable, Sendable {
    /// Where the value comes from.
    enum Source: Hashable, Sendable {
        /// POST /v1/items/:id/reveal with this field name.
        case reveal(String)
        /// POST /v1/items/:id/totp: the current code.
        case code
        /// A field the list carries.
        case text(String)
    }

    let id: String
    /// What the value is called: "Password", "Card number".
    let title: String
    let symbol: String
    let source: Source

    /// True when the value is a secret, so copying it asks for Face ID.
    var secret: Bool {
        if case .text = source { false } else { true }
    }
}

extension ChaaviItem {
    /// The values of the item that can be copied, secrets first (a password, then a code, then the type's other secrets), then
    /// plain fields. One secret is the item's smart copy; several make the copy control a menu.
    var copyFields: [ChaaviCopyField] {
        var secrets: [ChaaviCopyField] = []
        var plain: [ChaaviCopyField] = []
        /// secret adds a value Chaavi reveals on request.
        func secret(_ field: String, _ title: String, _ symbol: String) {
            secrets.append(ChaaviCopyField(id: field, title: title, symbol: symbol, source: .reveal(field)))
        }
        /// text adds a plain field, when the list carries it.
        func text(_ key: String, _ title: String, _ symbol: String, _ value: String?) {
            if let value { plain.append(ChaaviCopyField(id: key, title: title, symbol: symbol, source: .text(value))) }
        }
        switch type {
        case "login":
            if login?.hasPassword == true { secret("password", "Password", "key") }
            if login?.hasTotp == true { secrets.append(ChaaviCopyField(id: "code", title: "Code", symbol: "clock", source: .code)) }
            text("username", "Username", "person", login?.username)
        case "card":
            if detail?.has("number") == true { secret("number", "Card number", "creditcard") }
            if detail?.has("code") == true { secret("code", "Security code", "number") }
        case "bankAccount":
            if detail?.has("accountNumber") == true { secret("accountNumber", "Account number", "number") }
            if detail?.has("pin") == true { secret("pin", "PIN", "lock") }
            if detail?.has("iban") == true { secret("iban", "IBAN", "number") }
            text("routingNumber", "Routing number", "arrow.triangle.branch", detail?.text("routingNumber"))
        case "identity":
            if detail?.has("ssn") == true { secret("ssn", "Social security number", "number") }
            if detail?.has("passportNumber") == true { secret("passportNumber", "Passport number", "number") }
            if detail?.has("licenseNumber") == true { secret("licenseNumber", "License number", "number") }
            text("email", "Email", "envelope", detail?.text("email"))
        case "driversLicense":
            if detail?.has("licenseNumber") == true { secret("licenseNumber", "License number", "number") }
        case "passport":
            if detail?.has("passportNumber") == true { secret("passportNumber", "Passport number", "number") }
            if detail?.has("nationalIdentificationNumber") == true { secret("nationalIdentificationNumber", "National ID number", "number") }
        case "sshKey":
            if detail?.has("privateKey") == true { secret("privateKey", "Private key", "key") }
            text("publicKey", "Public key", "key", detail?.text("publicKey"))
        case "note":
            if hasNotes { secret("notes", "Note", "note.text") }
        default:
            break
        }
        return secrets + plain
    }
}
