import Foundation

/// The address pill's editing state, apart from any view: a tap on the pill begins it with the page's address; Return
/// commits what was typed (nothing when it is empty); a tap anywhere else, or the keyboard going away, cancels it and commits
/// nothing, so the pill shows the host again.
struct WebAddressEditor: Equatable {
    /// Whether the editor is open (the pill is a field with the keyboard).
    private(set) var isEditing = false
    /// What the field holds.
    var text = ""

    /// Opens the editor on `address`.
    mutating func begin(with address: String) {
        text = address
        isEditing = true
    }

    /// Return or Go: closes the editor and answers what was typed, nil when it was only blank.
    mutating func commit() -> String? {
        defer { (isEditing, text) = (false, "") }
        let typed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return isEditing && !typed.isEmpty ? typed : nil
    }

    /// A tap elsewhere or the keyboard going away: closes the editor and drops what was typed.
    mutating func cancel() {
        isEditing = false
        text = ""
    }
}
