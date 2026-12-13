import Foundation
import LocalAuthentication
import Testing
@testable import Khisso

/// What a Chaavi row says about an item, what can be copied from it, and the Face ID gate in front of every secret.
@MainActor
struct ChaaviPageTests {
    private let now = Date(timeIntervalSince1970: 1_795_000_000)

    private func decode(_ json: String) throws -> ChaaviItem {
        try ServiceJSON.verbatim.decode(ChaaviItem.self, from: Data(json.utf8))
    }

    @Test func aLoginSaysItsUsernameElseItsSite() throws {
        let named = try decode(#"{"id":"a","name":"A","favorite":false,"folderId":null,"type":"login","login":{"username":"ankur","uris":[{"uri":"github.com"}],"hasPassword":true,"hasTotp":false}}"#)
        let bare = try decode(#"{"id":"b","name":"B","favorite":false,"folderId":null,"type":"login","login":{"username":null,"uris":[{"uri":"https://www.github.com/login"}],"hasPassword":true,"hasTotp":false}}"#)
        #expect(named.summary(now: now) == "ankur")
        #expect(bare.summary(now: now) == "www.github.com")
    }

    @Test func otherTypesSayWhatTheirListCarriesElseWhenTheyChanged() throws {
        let card = try decode(#"{"id":"c","name":"C","favorite":false,"folderId":null,"type":"card","login":null,"revisionDate":"2026-11-02T18:11:52.486Z","card":{"brand":"Visa","expMonth":"08","expYear":"2028","hasNumber":true,"hasCode":true}}"#)
        let bare = try decode(#"{"id":"d","name":"D","favorite":false,"folderId":null,"type":"card","login":null,"revisionDate":"2026-11-02T18:11:52.486Z"}"#)
        let note = try decode(#"{"id":"e","name":"E","favorite":false,"folderId":null,"type":"note","login":null,"hasNotes":true,"revisionDate":"2026-11-02T18:11:52.486Z"}"#)
        #expect(card.summary(now: now) == "Visa \u{B7} 08/28")
        #expect(bare.summary(now: now)?.hasPrefix("Updated Nov") == true)
        #expect(note.summary(now: now)?.hasPrefix("Updated Nov") == true)
        #expect(try decode(#"{"id":"f","name":"F","favorite":false,"type":"note","login":null}"#).summary(now: now) == nil)
    }

    @Test func aSummaryNeverHoldsASecretOrATypeName() throws {
        let card = try decode(#"{"id":"c","name":"C","favorite":false,"type":"card","login":null,"card":{"number":"4242424242424242","hasNumber":true}}"#)
        #expect(card.summary(now: now) == nil)
        for type in ChaaviItem.types { #expect(ChaaviItem(id: "x", name: "X", type: type).summary(now: now) != ChaaviItem.kindName(type)) }
    }

    @Test func secretsComeFirstAndAPasswordLeads() throws {
        let both = try decode(#"{"id":"a","name":"A","favorite":false,"type":"login","login":{"username":"ankur","uris":[],"hasPassword":true,"hasTotp":true}}"#)
        #expect(both.copyFields.map(\.id) == ["password", "code", "username"])
        #expect(both.copyFields.filter(\.secret).count == 2)
        let only = try decode(#"{"id":"b","name":"B","favorite":false,"type":"login","login":{"username":null,"uris":[],"hasPassword":true,"hasTotp":false}}"#)
        #expect(only.copyFields.map(\.id) == ["password"])
        let codeOnly = try decode(#"{"id":"c","name":"C","favorite":false,"type":"login","login":{"username":null,"uris":[],"hasPassword":false,"hasTotp":true}}"#)
        #expect(codeOnly.copyFields.map(\.id) == ["code"])
    }

    @Test func everyTypeOffersOnlyWhatTheVaultHolds() throws {
        let card = try decode(#"{"id":"c","name":"C","favorite":false,"type":"card","login":null,"card":{"hasNumber":true,"hasCode":false}}"#)
        #expect(card.copyFields.map(\.id) == ["number"])
        let note = try decode(#"{"id":"n","name":"N","favorite":false,"type":"note","login":null,"hasNotes":true}"#)
        #expect(note.copyFields.map(\.id) == ["notes"])
        #expect(ChaaviItem(id: "x", name: "X", type: "passport").copyFields.isEmpty)
    }

    @Test func theGateOpensForFiveMinutesAndLocksAgain() async throws {
        var asked = 0
        let vault = VaultLock(confirm: { asked += 1 })
        #expect(!vault.isOpen && vault.expires == nil)
        try await vault.unlock()
        try await vault.unlock()
        #expect(asked == 1)
        let left = try #require(vault.expires).timeIntervalSinceNow
        #expect(vault.isOpen && left > 295 && left <= 300)
        vault.lock()
        #expect(!vault.isOpen && vault.expires == nil)
        try await vault.unlock()
        #expect(asked == 2)
    }

    @Test func openingAnItemAsksEveryTimeEvenWhileTheVaultIsOpen() async throws {
        var asked = 0
        let vault = VaultLock(confirm: { asked += 1 })
        try await vault.reconfirm()
        try await vault.unlock()
        try await vault.reconfirm()
        #expect(asked == 2)
        #expect(vault.isOpen)
    }

    @Test func aCancelledAFailedAndAnUnavailableFaceIDEachSaySo() {
        #expect(VaultLock.refusal(LAError(.userCancel)).reason == .cancelled)
        #expect(VaultLock.refusal(LAError(.systemCancel)).reason == .cancelled)
        #expect(VaultLock.refusal(LAError(.authenticationFailed)).reason == .failed)
        #expect(VaultLock.refusal(LAError(.biometryLockout)).reason == .failed)
        #expect(VaultLock.refusal(LAError(.passcodeNotSet)).reason == .unavailable)
        #expect(VaultLock.refusal(LAError(.biometryNotEnrolled)).reason == .unavailable)
        let messages = Set([LAError.userCancel, .authenticationFailed, .passcodeNotSet].map { VaultLock.refusal(LAError($0)).message })
        #expect(messages.count == 3)
    }

    @Test func aRefusedGateStaysLocked() async {
        struct No: Error {}
        let vault = VaultLock(confirm: { throw No() })
        await #expect(throws: No.self) { try await vault.unlock() }
        #expect(!vault.isOpen)
    }

    @Test func copyingASecretAsksFaceIDAndAPlainFieldDoesNot() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubProtocol.self]
        var asked = 0
        let store = ChaaviStore(chaavi: ChaaviClient(session: URLSession(configuration: config)), vault: VaultLock(confirm: { asked += 1 }))
        let item = ChaaviItem(id: "i1", name: "A", login: .init(username: "ankur", uris: [], hasPassword: true, hasTotp: true))
        let fields = Dictionary(uniqueKeysWithValues: item.copyFields.map { ($0.id, $0) })
        #expect(try await store.value(of: fields["username"]!, in: item) == "ankur")
        #expect(asked == 0)
        #expect(try await store.value(of: fields["password"]!, in: item) == "stub-secret-not-real")
        #expect(asked == 1)
        #expect(try await store.value(of: fields["code"]!, in: item) == "482913")
        #expect(asked == 1)
        store.vault.lock()
        _ = try await store.value(of: fields["password"]!, in: item)
        #expect(asked == 2)
    }
}

/// When and by whom an item was last used: what Chaavi serves, how it reads and how it orders the list.
struct ChaaviUsageTests {
    private let now = Date(timeIntervalSince1970: 1_795_000_000)

    private func item(_ id: String, _ name: String, usedHoursAgo: Double? = nil, by: String? = "thaali", how: String = "reveal", favorite: Bool = false) -> ChaaviItem {
        ChaaviItem(id: id, name: name, favorite: favorite, lastUsed: usedHoursAgo.map { .init(at: now.addingTimeInterval(-$0 * 3600), by: by, how: how) })
    }

    @Test func decodesLastUsedAndNull() throws {
        let used = try ServiceJSON.decoder.decode(ChaaviItem.self, from: Data(#"{"id":"a","name":"A","favorite":false,"type":"note","lastUsed":{"at":"2026-11-02T18:11:52.486Z","by":"browser-helper:b1","how":"login"}}"#.utf8))
        let never = try ServiceJSON.decoder.decode(ChaaviItem.self, from: Data(#"{"id":"b","name":"B","favorite":false,"type":"note","lastUsed":null}"#.utf8))
        #expect(used.lastUsed?.by == "browser-helper:b1" && used.lastUsed?.how == "login")
        #expect(never.lastUsed == nil)
    }

    @Test func namesTheActorAndTheUse() {
        func used(_ by: String?, _ how: String = "login") -> ChaaviItem.LastUsed { .init(at: now, by: by, how: how) }
        #expect(used("browser-helper:agent-7").actor == "Browser helper")
        #expect(used("terminal-helper:a").actor == "Terminal helper")
        #expect(used("thaali").actor == "Thaali")
        #expect(used("khisso", "copy").actor == "Khisso")
        #expect(used("khisso", "autofill").actor == "Khisso AutoFill")
        #expect(used("khisso-autofill").actor == "Khisso AutoFill")
        #expect(used(nil).actor == "Unknown")
        #expect(used("thaali", "totp").action == "one-time code")
    }

    @Test func rowsAndFactsSayWhenOrNever() {
        let used = item("a", "A", usedHoursAgo: 3, by: "browser-helper:x", how: "login")
        #expect(used.usedAge(now: now) == "3h" && !used.isStale(now: now))
        #expect(used.usedFacts(now: now).map(\.value) == ["3h ago", "Browser helper \u{B7} signed in"])
        let never = item("b", "B")
        #expect(never.usedAge(now: now) == "Never" && never.isStale(now: now))
        #expect(never.usedFacts(now: now).map(\.value) == ["Never"])
        #expect(item("c", "C", usedHoursAgo: 91 * 24).isStale(now: now))
    }

    @Test func ordersByRecentAndIdleWithNeverUsedAtTheEnds() {
        let items = [item("1", "b", usedHoursAgo: 5), item("2", "a"), item("3", "c", usedHoursAgo: 1), item("4", "d", usedHoursAgo: 900)]
        #expect(ChaaviStore.Order.recent.sorted(items).map(\.name) == ["c", "b", "d", "a"])
        #expect(ChaaviStore.Order.idle.sorted(items).map(\.name) == ["a", "d", "b", "c"])
        #expect(ChaaviStore.Order.name.sorted(items + [item("5", "z", favorite: true)]).map(\.name) == ["z", "a", "b", "c", "d"])
    }

    @Test func aUsedEventIsNotAChange() {
        #expect(ChaaviClient.event(from: #"data: {"type":"used","id":"abc","at":"2026-12-13T10:00:00.000Z"}"#) == .used(id: "abc"))
        #expect(ChaaviClient.event(from: #"data: {"type":"changed","at":"2026-12-13T10:00:00.000Z"}"#) == .changed)
        #expect(ChaaviClient.event(from: "data: not json") == .changed)
    }
}

/// A new item's body and form: every type Chaavi makes, its fields under the type's name, and a card checked as Chaavi checks it.
struct NewItemTests {
    @Test func aTypesFieldsGoOutUnderItsName() throws {
        var card = ChaaviNewItem(type: "card", name: "Test card")
        card.fields = ["number": "4111 1111 1111 1111", "brand": "", "expMonth": "8"]
        let json = try #require(String(data: try ServiceJSON.verbatimEncoder.encode(card), encoding: .utf8))
        #expect(json.contains(#""card":{"#) && json.contains(#""number":"4111 1111 1111 1111""#) && !json.contains("brand") && json.contains(#""expMonth":"8""#))
        let note = ChaaviNewItem(type: "note", name: "Test note", notes: "fake")
        #expect(!(String(data: try ServiceJSON.verbatimEncoder.encode(note), encoding: .utf8) ?? "").contains(#""note":"#))
    }

    @Test func everyTypeChaaviMakesHasAForm() {
        #expect(NewItemField.types == ["login", "note", "card", "identity", "bankAccount", "driversLicense", "passport", "sshKey"])
        for type in NewItemField.types where type != "login" && type != "note" { #expect(!NewItemField.fields(of: type).isEmpty) }
    }

    @Test func aCardIsCheckedAsChaaviChecksIt() {
        let field = { (key: String) in NewItemField.fields(of: "card").first { $0.key == key }! }
        #expect(field("number").problem("4111 1111 1111 1111", type: "card") == nil && field("number").problem("12", type: "card") != nil)
        #expect(field("expMonth").problem("12", type: "card") == nil && field("expMonth").problem("13", type: "card") != nil)
        #expect(field("expYear").problem("2029", type: "card") == nil && field("expYear").problem("29", type: "card") != nil)
        #expect(field("code").problem("123", type: "card") == nil && field("code").problem("12a", type: "card") != nil)
        #expect(field("number").problem("", type: "card") == nil)
    }
}
