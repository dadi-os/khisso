import Foundation
import Testing
@testable import Khisso

/// `file://` links as messages carry them, the same as thaali writes and reads.
struct FileLinkTests {
    @Test func writesEachSegmentEncodedAndAFolderWithATrailingSlash() {
        #expect(FileLink(path: "/var/home/ankur/Inbox/2026-11/My Photo (1).jpg", folder: false).href == "file:///var/home/ankur/Inbox/2026-11/My%20Photo%20%281%29.jpg")
        #expect(FileLink(path: "/var/home/ankur/Docs", folder: true).href == "file:///var/home/ankur/Docs/")
        #expect(FileLink(path: "/var/home/ankur/Docs/", folder: true).href == "file:///var/home/ankur/Docs/")
    }

    @Test func readsWhatItWrites() {
        for link in [FileLink(path: "/var/home/ankur/a b/c+d (2).pdf", folder: false), FileLink(path: "/var/home/ankur/Résumé", folder: true), FileLink(path: "/", folder: true)] {
            #expect(FileLink(href: link.href) == link)
        }
    }

    @Test func refusesWhatIsNotAnAbsoluteBoxPath() {
        #expect(FileLink(href: "https://example.com/a") == nil)
        #expect(FileLink(href: "file://relative/a") == nil)
        #expect(FileLink(href: "file:///var/home/ankur/../../etc/passwd") == nil)
        #expect(FileLink(href: "file:///var/./home") == nil)
        #expect(FileLink(href: "file:///bad%ZZ") == nil)
    }

    @Test func writesMarkdownWithTheNameAsItsTextAndBracketsEscaped() {
        #expect(FileLink(path: "/var/home/ankur/a [1].txt", folder: false).markdown == "[a \\[1\\].txt](file:///var/home/ankur/a%20%5B1%5D.txt)")
    }

    @Test func putsUploadsInTheMonthsInboxInLocalTime() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/Detroit"))
        let lateOnTheLastDay = try #require(calendar.date(from: DateComponents(year: 2026, month: 10, day: 31, hour: 23, minute: 30)))
        #expect(FileLink.inboxFolder(lateOnTheLastDay, calendar: calendar) == "/var/home/ankur/Inbox/2026-10")
        #expect(FileLink.inboxFolder(lateOnTheLastDay.addingTimeInterval(3_600), calendar: calendar) == "/var/home/ankur/Inbox/2026-11")
    }

    @Test func splitsTheLinksAMessageOpensWithFromTheText() {
        let one = FileLink(path: "/var/home/ankur/Inbox/2026-11/a.pdf", folder: false)
        let two = FileLink(path: "/var/home/ankur/Inbox/2026-11/b (2).jpg", folder: false)
        let opening = FileLink.leading(in: "\(one.markdown)\n\(two.markdown)\nsee these\nand \(one.markdown)")
        #expect(opening.links == [one, two])
        #expect(opening.rest == "see these\nand \(one.markdown)")
        #expect(FileLink.leading(in: "just words").links.isEmpty)
        #expect(FileLink.leading(in: one.markdown).rest.isEmpty)
    }

    @Test func keepsFileLinksWhenWordingMarkdownLinks() {
        let link = FileLink(path: "/var/home/ankur/a b.pdf", folder: false).markdown
        #expect(LinkFormat.normalize("see \(link) and [x](javascript:alert(1))") == "see \(link) and x")
    }

    @Test func tellsAGonePathFromAFailure() {
        #expect(BoxFiles.isGone(ServiceError(status: 404, type: "not_found", message: "gone")))
        #expect(!BoxFiles.isGone(ServiceError(status: 403, type: "forbidden", message: "no")))
        #expect(!BoxFiles.isGone(URLError(.timedOut)))
    }
}

/// Files go to the Inbox through Nas, and the message carries a link to where each landed.
@MainActor
struct InboxTests {
    private struct Refused: LocalizedError { var errorDescription: String? { "disk full" } }

    private func file(_ name: String) -> DraftFile {
        DraftFile(name: name, mediaType: "application/pdf", url: URL(filePath: "/tmp/\(name)"))
    }

    private let now = Date(timeIntervalSince1970: 1_795_000_000)

    @Test func linksEachUploadedFileThenTheTypedWords() {
        let paths = ["/var/home/ankur/Inbox/2026-11/a.pdf", "/var/home/ankur/Inbox/2026-11/b (2).pdf"]
        #expect(Inbox.message(paths: paths, typed: "  here you go \n") == "[a.pdf](file:///var/home/ankur/Inbox/2026-11/a.pdf)\n[b (2).pdf](file:///var/home/ankur/Inbox/2026-11/b%20%282%29.pdf)\nhere you go")
        #expect(Inbox.message(paths: paths.dropLast(), typed: " ") == "[a.pdf](file:///var/home/ankur/Inbox/2026-11/a.pdf)")
        #expect(Inbox.message(paths: [], typed: "hi") == "hi")
    }

    @Test func uploadsToTheMonthsFolderAndLinksWhereNasPutThem() async throws {
        var files = [file("a.pdf"), file("b.pdf")]
        var folders: [String] = []
        let paths = try await Inbox.upload(files, now: now, put: { folder, file in
            folders.append(folder)
            return NasUploaded(path: "\(folder)/\(file.name == "b.pdf" ? "b (2).pdf" : file.name)", name: file.name, size: 1)
        }, report: { files.setUpload($0, $1) })
        let folder = FileLink.inboxFolder(now)
        #expect(folders == [folder, folder])
        #expect(paths == ["\(folder)/a.pdf", "\(folder)/b (2).pdf"])
        #expect(files.map(\.upload) == [.uploaded(path: paths[0]), .uploaded(path: paths[1])])
    }

    @Test func aFailureTriesEveryFileKeepsEachStateAndThrows() async {
        var files = [file("a.pdf"), file("b.pdf"), file("c.pdf")]
        var tried: [String] = []
        var thrown: UploadFailed?
        do {
            _ = try await Inbox.upload(files, now: now, put: { folder, file in
                tried.append(file.name)
                if file.name == "b.pdf" { throw Refused() }
                return NasUploaded(path: "\(folder)/\(file.name)", name: file.name, size: 1)
            }, report: { files.setUpload($0, $1) })
        } catch let error as UploadFailed {
            thrown = error
        } catch {
            Issue.record("unexpected \(error)")
        }
        #expect(thrown == UploadFailed(failed: 1))
        #expect(tried == ["a.pdf", "b.pdf", "c.pdf"])
        #expect(files.map(\.upload) == [.uploaded(path: "\(FileLink.inboxFolder(now))/a.pdf"), .failed("disk full"), .uploaded(path: "\(FileLink.inboxFolder(now))/c.pdf")])
        #expect(UploadFailed(failed: 1).localizedDescription == "1 file did not upload")
        #expect(UploadFailed(failed: 2).localizedDescription == "2 files did not upload")
    }

    @Test func aRetrySkipsFilesAlreadyOnTheBox() async throws {
        let folder = FileLink.inboxFolder(now)
        var files = [file("a.pdf"), file("b.pdf")]
        files[0].upload = .uploaded(path: "\(folder)/a.pdf")
        files[1].upload = .failed("disk full")
        var tried: [String] = []
        let paths = try await Inbox.upload(files, now: now, put: { folder, file in
            tried.append(file.name)
            return NasUploaded(path: "\(folder)/\(file.name)", name: file.name, size: 1)
        }, report: { files.setUpload($0, $1) })
        #expect(tried == ["b.pdf"])
        #expect(paths == ["\(folder)/a.pdf", "\(folder)/b.pdf"])
    }

    @Test func aStagedFileAloneIsAMessageToSend() {
        #expect(ThreadDraft.canSend(text: "", files: 1, sending: false))
        let draft = ThreadDraft()
        draft.text = "words"
        draft.files = [file("a.pdf")]
        #expect(draft.canSend)
    }
}

/// What Nas answers for a file, read as the app's types.
struct NasFileDecodingTests {
    @Test func decodesAnEntryWithOrWithoutFractionalSeconds() throws {
        for modified in ["2026-11-26T15:38:54Z", "2026-11-26T15:38:54.123456789Z"] {
            let json = #"{"name":"a.pdf","path":"/var/home/ankur/a.pdf","kind":"file","size":10,"modified":"\#(modified)","media_type":"application/pdf"}"#
            let entry = try ServiceJSON.decoder.decode(NasFileEntry.self, from: Data(json.utf8))
            #expect(entry.kind == .file && entry.mediaType == "application/pdf" && entry.size == 10)
        }
    }

    @Test func decodesWhereAnUploadLanded() throws {
        let uploaded = try ServiceJSON.decoder.decode(NasUploaded.self, from: Data(#"{"path":"/var/home/ankur/Inbox/2026-11/a (2).pdf","name":"a (2).pdf","size":4}"#.utf8))
        #expect(uploaded.path.hasSuffix("a (2).pdf") && uploaded.size == 4)
    }
}
