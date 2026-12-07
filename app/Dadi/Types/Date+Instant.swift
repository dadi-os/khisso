import Foundation

extension Date {
    /// A time as Hath writes it: an ISO 8601 instant with or without fractional seconds. Some payloads and
    /// some carry whole seconds with an offset, the rest of Hath's payloads milliseconds.
    static func hathInstant(_ text: String) -> Date? {
        (try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
            ?? (try? Date(text, strategy: Date.ISO8601FormatStyle()))
    }
}

extension KeyedDecodingContainer {
    /// The instant at `key`, read with `Date.hathInstant`.
    func decodeInstant(forKey key: Key) throws -> Date {
        let text = try decode(String.self, forKey: key)
        guard let date = Date.hathInstant(text) else {
            throw DecodingError.dataCorruptedError(forKey: key, in: self, debugDescription: "not an ISO 8601 date: \(text)")
        }
        return date
    }

    /// The instant at `key`, nil when absent or null.
    func decodeInstantIfPresent(forKey key: Key) throws -> Date? {
        try contains(key) && !(try decodeNil(forKey: key)) ? decodeInstant(forKey: key) : nil
    }
}
