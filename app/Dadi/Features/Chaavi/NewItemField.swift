import Foundation

/// NewItemField is one field of a new item's form, as Chaavi's create schema lists the type's own fields
/// (chaavi/src/dadi/schemas.rs): its key, its label, whether it is a secret (typed into a secure field with an eye), the
/// keyboard it wants, and Chaavi's longest value. Cards also carry Chaavi's rules for the number, expiry and code.
struct NewItemField: Identifiable, Hashable, Sendable {
    /// The keyboard and text handling a field wants.
    enum Input: Hashable, Sendable {
        case text, name, number, email, url, phone, multiline
    }

    let key: String
    let label: String
    var secret = false
    var input = Input.text
    /// Chaavi's longest value for the field.
    var limit = 200

    var id: String { key }

    /// Every type Chaavi makes, in the order the picker lists them.
    static let types = ["login", "note", "card", "identity", "bankAccount", "driversLicense", "passport", "sshKey"]

    /// The own fields of `type`, in the order its form lists them; empty for a login and a note, which have forms of their own.
    static func fields(of type: String) -> [NewItemField] {
        switch type {
        case "card":
            [.init(key: "cardholderName", label: "Cardholder", input: .name), .init(key: "number", label: "Card number", secret: true, input: .number, limit: 100),
             .init(key: "expMonth", label: "Expiry month", input: .number, limit: 2), .init(key: "expYear", label: "Expiry year", input: .number, limit: 4),
             .init(key: "code", label: "Security code", secret: true, input: .number, limit: 4), .init(key: "brand", label: "Brand", limit: 50)]
        case "identity":
            [.init(key: "title", label: "Title", limit: 30), .init(key: "firstName", label: "First name", input: .name), .init(key: "middleName", label: "Middle name", input: .name),
             .init(key: "lastName", label: "Last name", input: .name), .init(key: "email", label: "Email", input: .email, limit: 320), .init(key: "phone", label: "Phone", input: .phone, limit: 50),
             .init(key: "username", label: "Username", limit: 320), .init(key: "company", label: "Company"), .init(key: "address1", label: "Address"),
             .init(key: "address2", label: "Address line 2"), .init(key: "address3", label: "Address line 3"), .init(key: "city", label: "City", limit: 100),
             .init(key: "state", label: "State", limit: 100), .init(key: "postalCode", label: "Postal code", limit: 30), .init(key: "country", label: "Country", limit: 100),
             .init(key: "ssn", label: "Social security number", secret: true, input: .number, limit: 50), .init(key: "passportNumber", label: "Passport number", secret: true, limit: 50),
             .init(key: "licenseNumber", label: "License number", secret: true, limit: 50)]
        case "bankAccount":
            [.init(key: "bankName", label: "Bank"), .init(key: "nameOnAccount", label: "Name on account", input: .name), .init(key: "accountType", label: "Account type", limit: 50),
             .init(key: "accountNumber", label: "Account number", secret: true, input: .number, limit: 50), .init(key: "routingNumber", label: "Routing number", input: .number, limit: 50),
             .init(key: "branchNumber", label: "Branch number", limit: 50), .init(key: "swiftCode", label: "SWIFT code", limit: 20), .init(key: "iban", label: "IBAN", secret: true, limit: 50),
             .init(key: "pin", label: "PIN", secret: true, input: .number, limit: 20), .init(key: "bankContactPhone", label: "Bank's phone", input: .phone, limit: 50)]
        case "driversLicense":
            [.init(key: "firstName", label: "First name", input: .name), .init(key: "middleName", label: "Middle name", input: .name), .init(key: "lastName", label: "Last name", input: .name),
             .init(key: "licenseNumber", label: "License number", secret: true, limit: 50), .init(key: "licenseClass", label: "Class", limit: 30),
             .init(key: "dateOfBirth", label: "Date of birth", limit: 30), .init(key: "issuingState", label: "State", limit: 100), .init(key: "issuingCountry", label: "Country", limit: 100),
             .init(key: "issueDate", label: "Issued", limit: 30), .init(key: "expirationDate", label: "Expires", limit: 30), .init(key: "issuingAuthority", label: "Issuing authority")]
        case "passport":
            [.init(key: "givenName", label: "Given name", input: .name), .init(key: "surname", label: "Surname", input: .name),
             .init(key: "passportNumber", label: "Passport number", secret: true, limit: 50), .init(key: "nationality", label: "Nationality", limit: 100),
             .init(key: "issuingCountry", label: "Country", limit: 100), .init(key: "dateOfBirth", label: "Date of birth", limit: 30), .init(key: "birthPlace", label: "Place of birth"),
             .init(key: "sex", label: "Sex", limit: 30), .init(key: "passportType", label: "Type", limit: 30), .init(key: "issueDate", label: "Issued", limit: 30),
             .init(key: "expirationDate", label: "Expires", limit: 30), .init(key: "issuingAuthority", label: "Issuing authority")]
        case "sshKey":
            [.init(key: "privateKey", label: "Private key", secret: true, input: .multiline, limit: 20000), .init(key: "publicKey", label: "Public key", input: .multiline, limit: 20000),
             .init(key: "keyFingerprint", label: "Fingerprint", limit: 200)]
        default:
            []
        }
    }

    /// Why `value` cannot be saved in this field, or nil: too long, or, on a card, not Chaavi's shape for a number, an
    /// expiry month or year, or a security code. An empty value is never a problem here.
    func problem(_ value: String, type: String) -> String? {
        if value.isEmpty { return nil }
        if value.count > limit { return "At most \(limit) characters." }
        guard type == "card" else { return nil }
        let digits = value.filter(\.isNumber)
        switch key {
        case "number":
            let shape = value.allSatisfy { $0.isNumber || $0 == " " || $0 == "-" }
            return shape && (12...19).contains(digits.count) ? nil : "12 to 19 digits."
        case "expMonth":
            return Int(value).map { (1...12).contains($0) } == true ? nil : "A month from 1 to 12."
        case "expYear":
            return value.count == 4 && digits.count == 4 ? nil : "Four digits, like 2029."
        case "code":
            return (3...4).contains(value.count) && digits.count == value.count ? nil : "3 or 4 digits."
        default:
            return nil
        }
    }
}
