import Foundation
import Testing
@testable import Khisso

/// A text file open for editing, against the box: thaali's rules.
struct FileDocTests {
    private let read = FileDoc.Version(text: "one\n", etag: "a")
    private let theirs = FileDoc.Version(text: "one\ntwo\n", etag: "b")
    private let helper = FileDoc.Change(by: "helper:t1", at: Date(timeIntervalSince1970: 0))

    @Test func aSaveMovesTheBaseAndClearsTheEdit() {
        var doc = FileDoc(read)
        #expect(!doc.saves)
        doc.step(.edited(dirty: true))
        #expect(doc.saves)
        doc.step(.saving)
        #expect(!doc.saves, "one save at a time")
        doc.step(.saved(.init(text: "mine\n", etag: "c")))
        #expect(doc.base.etag == "c" && !doc.dirty && !doc.saving)
    }

    @Test func aChangeOnTheBoxNeverReplacesUnsavedEdits() {
        var doc = FileDoc(read)
        doc.step(.edited(dirty: true))
        doc.step(.changed(etag: "b", helper))
        #expect(doc.pending == helper && doc.base == read && !doc.saves, "the edits stay and nothing is saved over the change")
        var clean = FileDoc(read)
        clean.step(.changed(etag: "b", helper))
        #expect(clean.pending == nil, "a clean file follows instead")
        clean.step(.followed(theirs, helper))
        #expect(clean.base == theirs && clean.followedFrom == read && clean.followedBy == helper)
        var echo = FileDoc(read)
        echo.step(.edited(dirty: true))
        echo.step(.changed(etag: "a", helper))
        #expect(echo.pending == nil, "the box naming the version already held is no change")
    }

    @Test func aRefusedSaveHoldsBothVersionsForTheChoice() {
        var doc = FileDoc(read)
        doc.step(.edited(dirty: true))
        doc.step(.saving)
        doc.step(.refused(theirs: theirs, helper))
        #expect(doc.conflict?.theirs == theirs && doc.dirty && !doc.saving && !doc.saves)
        var mine = doc
        mine.step(.kept)
        #expect(mine.conflict == nil && mine.base == theirs && mine.dirty && mine.saves, "keeping mine saves over the version that was seen, by name")
        var taken = doc
        taken.step(.reloaded(theirs))
        #expect(taken.conflict == nil && taken.base == theirs && !taken.dirty)
    }

    @Test func aFailedSaveKeepsTheEdit() {
        var doc = FileDoc(read)
        doc.step(.edited(dirty: true))
        doc.step(.saving)
        doc.step(.failed)
        #expect(doc.dirty && doc.saves && doc.base == read)
        #expect(helper.who == "a helper" && FileDoc.Change(by: "user", at: .now).who == "you" && FileDoc.Change(by: "unknown", at: .now).who == "something on the box")
    }
}
