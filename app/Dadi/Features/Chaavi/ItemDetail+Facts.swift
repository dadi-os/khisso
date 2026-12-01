import Foundation

extension ItemDetail {
    /// The type's own non-secret fields, labelled, in the order a card or a form lists them.
    static func facts(of item: ChaaviItem) -> [(label: String, value: String)] {
        let keys: [(String, String)] = switch item.type {
        case "card": [("cardholderName", "Cardholder"), ("brand", "Brand"), ("expMonth", "Expires month"), ("expYear", "Expires year")]
        case "bankAccount": [("bankName", "Bank"), ("accountType", "Account type"), ("routingNumber", "Routing number")]
        case "identity": [("email", "Email"), ("phone", "Phone"), ("company", "Company")]
        case "driversLicense": [("issuingState", "State"), ("licenseClass", "Class"), ("expirationDate", "Expires")]
        case "passport": [("issuingCountry", "Country"), ("nationality", "Nationality"), ("expirationDate", "Expires")]
        case "sshKey": [("keyFingerprint", "Fingerprint")]
        default: []
        }
        return keys.compactMap { key, label in item.detail?.text(key).map { (label: label, value: $0) } }
    }
}

extension String {
    /// "123456" as "123 456".
    var chunked: String {
        count == 6 ? "\(prefix(3)) \(suffix(3))" : self
    }
}
