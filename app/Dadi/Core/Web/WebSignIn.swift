import CryptoKit
import Foundation
import WebKit

/// One cookie as the sign-in blob holds it, the shape Thaali writes: names are snake case, `expires` is Unix seconds and
/// absent for a session cookie.
struct WebSavedCookie: Codable, Sendable, Hashable {
    let name: String
    let value: String
    let domain: String
    let path: String
    /// Whether the cookie travels only over https.
    let secure: Bool
    /// Whether page scripts cannot read it.
    let httpOnly: Bool
    /// `Lax`, `Strict` or `None`; nil when the cookie names none.
    let sameSite: String?
    /// When it ends, in Unix seconds; nil for a session cookie.
    let expires: Int?

    private enum CodingKeys: String, CodingKey {
        case name, value, domain, path, secure, expires
        case httpOnly = "http_only"
        case sameSite = "same_site"
    }

    /// The cookie WebKit holds, as the blob keeps it.
    init(_ cookie: HTTPCookie) {
        name = cookie.name
        value = cookie.value
        domain = cookie.domain
        path = cookie.path
        secure = cookie.isSecure
        httpOnly = cookie.isHTTPOnly
        sameSite = cookie.sameSitePolicy.map { $0.rawValue.lowercased() == "strict" ? "Strict" : "Lax" }
        expires = cookie.expiresDate.map { Int($0.timeIntervalSince1970) }
    }

    /// The cookie for WebKit; nil when its fields do not make one, or it has already expired.
    var httpCookie: HTTPCookie? {
        var properties: [HTTPCookiePropertyKey: Any] = [.name: name, .value: value, .domain: domain, .path: path]
        if secure { properties[.secure] = "TRUE" }
        if httpOnly { properties[HTTPCookiePropertyKey("HttpOnly")] = "TRUE" }
        if let sameSite, sameSite == "Lax" || sameSite == "Strict" { properties[.sameSitePolicy] = sameSite.lowercased() }
        if let expires {
            let date = Date(timeIntervalSince1970: TimeInterval(expires))
            guard date > .now else { return nil }
            properties[.expires] = date
        }
        return HTTPCookie(properties: properties)
    }
}

/// What a space's sign-ins are: its cookies, and its localStorage by origin. Sealed, it is the blob Nas keeps per workspace;
/// the format is Thaali's (`src-tauri/src/sync.rs`), so a sign-in made there opens here and the other way round.
struct WebSignIn: Codable, Sendable, Equatable {
    var v = 1
    var cookies: [WebSavedCookie] = []
    var localStorage: [String: [String: String]] = [:]

    private enum CodingKeys: String, CodingKey {
        case v, cookies
        case localStorage = "local_storage"
    }

    /// A single origin's localStorage past this many bytes is left out.
    static let originCap = 1_000_000

    /// `other` over this: for every domain `other` holds a cookie of, its cookies replace this one's; this one's other domains
    /// stay; localStorage is replaced per origin.
    func merged(with other: WebSignIn) -> WebSignIn {
        let held = Set(other.cookies.map(\.domain))
        var result = WebSignIn(cookies: cookies.filter { !held.contains($0.domain) } + other.cookies, localStorage: localStorage)
        for (origin, items) in other.localStorage { result.localStorage[origin] = items }
        return result
    }

    /// Whether it holds nothing.
    var isEmpty: Bool { cookies.isEmpty && localStorage.isEmpty }

    /// The key every device derives from the sign-in key's secret (the password of the Chaavi login `dadi-browser-sync`).
    static func key(secret: String) -> SymmetricKey {
        SymmetricKey(data: SHA256.hash(data: Data("dadi-browser-sync/v1\0\(secret)".utf8)))
    }

    /// The blob: a random 12-byte nonce, then the AES-256-GCM ciphertext and its 16-byte tag, with the workspace id as the
    /// authenticated data, so a blob opens only for the workspace it was sealed for.
    func sealed(with key: SymmetricKey, workspace: String) throws -> Data {
        let plain = try JSONEncoder().encode(self)
        guard let combined = try AES.GCM.seal(plain, using: key, authenticating: Data(workspace.utf8)).combined else {
            throw WebSignInError.unreadable
        }
        return combined
    }

    /// Reads a blob; throws `WebSignInError.wrongKey` when it does not open with this key for this workspace.
    static func open(_ blob: Data, with key: SymmetricKey, workspace: String) throws -> WebSignIn {
        guard blob.count > 28 else { throw WebSignInError.unreadable }
        let plain: Data
        do {
            plain = try AES.GCM.open(AES.GCM.SealedBox(combined: blob), using: key, authenticating: Data(workspace.utf8))
        } catch {
            throw WebSignInError.wrongKey
        }
        do { return try JSONDecoder().decode(WebSignIn.self, from: plain) } catch { throw WebSignInError.unreadable }
    }

    /// A document-start script that puts the saved localStorage of the page's origin in, keeping any key the page already set;
    /// nil when there is none to restore.
    var restoreScript: String? {
        guard !localStorage.isEmpty, let map = try? JSONEncoder().encode(localStorage), let text = String(data: map, encoding: .utf8) else { return nil }
        return "(()=>{try{const m=\(text)[location.origin];if(!m)return;for(const k in m){if(localStorage.getItem(k)===null)localStorage.setItem(k,m[k]);}}catch(e){}})();"
    }

    /// A document-start script that reports the page's localStorage to the `dadiStorage` handler when the page is hidden or left.
    static let captureScript = """
    (()=>{const snap=()=>{try{if(location.origin==='null')return;const o={};for(let i=0;i<localStorage.length;i++){const k=localStorage.key(i);o[k]=localStorage.getItem(k);}\
    window.webkit.messageHandlers.dadiStorage.postMessage({origin:location.origin,items:o});}catch(e){}};\
    addEventListener('pagehide',snap);document.addEventListener('visibilitychange',()=>{if(document.visibilityState==='hidden')snap();});})();
    """
}

/// Why a sign-in blob could not be used.
enum WebSignInError: LocalizedError, Equatable {
    /// The blob is damaged or not a sign-in.
    case unreadable
    /// The blob does not open with this device's key.
    case wrongKey

    var errorDescription: String? {
        switch self {
        case .unreadable: "The saved sign-ins can't be read."
        case .wrongKey: "Can't read what was saved: it was sealed with another key."
        }
    }
}
