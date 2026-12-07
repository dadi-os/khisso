import AuthenticationServices
import CryptoKit
import Foundation
import Testing
@testable import Khisso

/// AutoFill: which logins fit a site, the identities the app stores, the passkey assertion the extension signs, and the
/// shapes Chaavi answers with. The extension's view controller needs the system and is checked on a device.
@Suite struct AutofillTests {
    private func login(_ id: String, _ name: String, _ username: String? = "ankur", sites: [String], password: Bool = true, totp: Bool = false, favorite: Bool = false, passkeys: [ChaaviItem.Passkey]? = nil) -> ChaaviItem {
        ChaaviItem(id: id, name: name, favorite: favorite, login: .init(username: username, uris: sites.map { .init(uri: $0) }, hasPassword: password, hasTotp: totp, passkeys: passkeys))
    }

    // MARK: Matching

    @Test func hostsReadDomainsAndURLs() {
        #expect(AutofillMatch.host(of: "Example.com") == "example.com")
        #expect(AutofillMatch.host(of: "https://login.example.com/path?x=1") == "login.example.com")
        #expect(AutofillMatch.host(of: "login.example.com:8443") == "login.example.com")
        #expect(AutofillMatch.host(of: "  ") == nil)
    }

    @Test func subdomainsRelateButSuffixesDoNot() {
        #expect(AutofillMatch.Closeness(itemHost: "example.com", target: "example.com") == .same)
        #expect(AutofillMatch.Closeness(itemHost: "example.com", target: "login.example.com") == .related)
        #expect(AutofillMatch.Closeness(itemHost: "login.example.com", target: "example.com") == .related)
        #expect(AutofillMatch.Closeness(itemHost: "badexample.com", target: "example.com") == nil)
        #expect(AutofillMatch.Closeness(itemHost: "com", target: "example.com") == nil)
        #expect(AutofillMatch.Closeness(itemHost: "example.com", target: "com") == nil)
    }

    @Test func matchesLeadAndTheMostSpecificIdentifierWins() {
        let exact = login("1", "Exact", sites: ["https://login.example.com"])
        let parent = login("2", "Parent", sites: ["example.com"], favorite: true)
        let other = login("3", "Other", sites: ["other.org"])
        let none = login("4", "Bare", sites: [])
        let ordered = AutofillMatch.order([other, parent, none, exact], for: ["login.example.com", "example.com"])
        #expect(ordered.matches.map(\.id) == ["1", "2"])
        #expect(ordered.rest.map(\.id) == ["4", "3"])
        #expect(AutofillMatch.order([other, exact], for: []).rest.count == 2)
    }

    @Test func searchReadsNameUsernameAndSite() {
        let item = login("1", "GitHub", "ankur-d", sites: ["https://github.com/login"])
        #expect(AutofillMatch.matches(item, query: "hub"))
        #expect(AutofillMatch.matches(item, query: "ankur github.com"))
        #expect(!AutofillMatch.matches(item, query: "gitlab"))
        #expect(AutofillMatch.matches(item, query: " "))
    }

    // MARK: Identities

    @Test func aLoginBecomesOnePasswordAndCodeIdentityPerSite() throws {
        let item = login("a1", "GitHub", "ankur", sites: ["https://github.com/login", "gist.github.com"], totp: true)
        let identities = CredentialIdentities.identities(for: [item])
        let passwords = identities.compactMap { $0 as? ASPasswordCredentialIdentity }
        let codes = identities.compactMap { $0 as? ASOneTimeCodeCredentialIdentity }
        #expect(passwords.map(\.serviceIdentifier.identifier) == ["github.com", "gist.github.com"])
        #expect(passwords.allSatisfy { $0.user == "ankur" && $0.recordIdentifier == "a1" && $0.serviceIdentifier.type == .domain })
        #expect(codes.map(\.serviceIdentifier.identifier) == ["github.com", "gist.github.com"])
        #expect(codes.allSatisfy { $0.label == "GitHub" && $0.recordIdentifier == "a1" })
    }

    @Test func identitiesSkipWhatCannotFill() {
        let noPassword = login("1", "Code only", sites: ["a.com"], password: false)
        let card = ChaaviItem(id: "2", name: "Card", type: "card")
        let noSite = login("3", "No site", sites: [])
        #expect(CredentialIdentities.identities(for: [noPassword, card, noSite]).isEmpty)
        let unnamed = login("4", "Router", nil, sites: ["router.dadi"])
        #expect((CredentialIdentities.identities(for: [unnamed]).first as? ASPasswordCredentialIdentity)?.user == "Router")
    }

    @Test func aPasskeyBecomesAnIdentityWithoutItsKey() throws {
        let item = login("p1", "GitHub", "ankur", sites: ["github.com"], password: false, passkeys: [.init(rpId: "github.com", userName: "ankur@work")])
        let passkey = ChaaviPasskey(credentialId: Data([1, 2, 3]).base64EncodedString(), rpId: "github.com", privateKey: "SECRET", userHandle: Data([9]).base64EncodedString(), signCount: 0, resident: true)
        let identities = CredentialIdentities.identities(for: [item], passkeys: ["p1": passkey])
        let identity = try #require(identities.first as? ASPasskeyCredentialIdentity)
        #expect(identities.count == 1)
        #expect(identity.relyingPartyIdentifier == "github.com" && identity.userName == "ankur@work" && identity.recordIdentifier == "p1")
        #expect(identity.credentialID == Data([1, 2, 3]) && identity.userHandle == Data([9]))
    }

    // MARK: Passkey assertion

    private func passkey(_ key: P256.Signing.PrivateKey, rp: String = "example.com", count: Int = 7) -> ChaaviPasskey {
        ChaaviPasskey(credentialId: Data([1, 2, 3, 4]).base64EncodedString(), rpId: rp, privateKey: key.derRepresentation.base64EncodedString(), userHandle: Data([5, 6]).base64EncodedString(), signCount: count, resident: true)
    }

    @Test func anAssertionIsASignatureOverTheAuthenticatorDataAndClientDataHash() throws {
        let key = P256.Signing.PrivateKey()
        let hash = Data(SHA256.hash(data: Data("client data".utf8)))
        let ask = PasskeyAsk(relyingParty: "example.com", clientDataHash: hash, allowedCredentials: [])
        let assertion = try PasskeyAssertion.sign(passkey(key), for: ask)
        #expect(assertion.authenticatorData.prefix(32) == Data(SHA256.hash(data: Data("example.com".utf8))))
        #expect(assertion.authenticatorData[32] == PasskeyAssertion.flags)
        #expect(assertion.authenticatorData.suffix(4) == Data([0, 0, 0, 7]))
        let signature = try P256.Signing.ECDSASignature(derRepresentation: assertion.signature)
        #expect(key.publicKey.isValidSignature(signature, for: assertion.authenticatorData + hash))
        #expect(assertion.credentialID == Data([1, 2, 3, 4]) && assertion.userHandle == Data([5, 6]) && assertion.relyingParty == "example.com")
    }

    @Test func anAskNamingOtherCredentialsOrSitesIsRefused() throws {
        let key = P256.Signing.PrivateKey()
        let hash = Data(repeating: 1, count: 32)
        #expect(throws: PasskeyAssertion.Failure.mismatch) {
            try PasskeyAssertion.sign(passkey(key), for: PasskeyAsk(relyingParty: "other.com", clientDataHash: hash, allowedCredentials: []))
        }
        #expect(throws: PasskeyAssertion.Failure.mismatch) {
            try PasskeyAssertion.sign(passkey(key), for: PasskeyAsk(relyingParty: "example.com", clientDataHash: hash, allowedCredentials: [Data([9])]))
        }
        _ = try PasskeyAssertion.sign(passkey(key), for: PasskeyAsk(relyingParty: "example.com", clientDataHash: hash, allowedCredentials: [Data([9]), Data([1, 2, 3, 4])]))
    }

    @Test func aBrokenKeyIsUnreadableNotACrash() {
        let broken = ChaaviPasskey(credentialId: "AQID", rpId: "example.com", privateKey: "AAAA", userHandle: "", signCount: 0, resident: false)
        #expect(throws: PasskeyAssertion.Failure.unreadable) {
            try PasskeyAssertion.sign(broken, for: PasskeyAsk(relyingParty: "example.com", clientDataHash: Data(), allowedCredentials: []))
        }
    }

    // MARK: Chaavi's shapes

    @Test func chaaviAnswersDecode() throws {
        let login = try ServiceJSON.decoder.decode(ChaaviLogin.self, from: Data(#"{"username":null,"password":"pw"}"#.utf8))
        #expect(login.username == nil && login.password == "pw")
        let passkey = try ServiceJSON.decoder.decode(ChaaviPasskey.self, from: Data(#"{"credentialId":"AQID","rpId":"github.com","privateKey":"AQID","userHandle":"","signCount":7,"resident":true}"#.utf8))
        #expect(passkey.credentialID == Data([1, 2, 3]) && passkey.signCount == 7 && passkey.userHandleBytes == Data())
        let listed = try ServiceJSON.decoder.decode(ChaaviItem.self, from: Data(#"{"id":"1","name":"GitHub","favorite":false,"type":"login","login":{"username":"a","uris":[{"uri":"github.com"}],"hasPassword":true,"hasTotp":false,"passkeys":[{"rpId":"github.com","userName":"a","creationDate":"2026-01-01T00:00:00.000Z"}]}}"#.utf8))
        #expect(listed.login?.passkeys == [.init(rpId: "github.com", userName: "a")])
        let older = try ServiceJSON.decoder.decode(ChaaviItem.self, from: Data(#"{"id":"1","name":"GitHub","favorite":false,"type":"login","login":{"uris":[],"hasPassword":true,"hasTotp":false}}"#.utf8))
        #expect(older.login?.passkeys == nil)
    }
}
