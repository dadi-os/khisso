import Foundation
import Testing

/// Rules about how the app is laid out, checked by reading its sources. Each rule that has existing offenders keeps them in
/// `ArchitectureAllowlist`, which may only shrink: a new offender fails the rule, and so does an allowlist entry that is no
/// longer an offender, until it is deleted.
@Suite struct ArchitectureTests {
    /// Fails with every new offender and every stale allowlist entry named.
    private func enforce(_ rule: String, _ fix: String, offenders: Set<String>, allowed: Set<String>) {
        let added = offenders.subtracting(allowed).sorted()
        let stale = allowed.subtracting(offenders).sorted()
        #expect(added.isEmpty, "\(rule): \(fix)\n  new:\n    \(added.joined(separator: "\n    "))")
        #expect(stale.isEmpty, "\(rule): these now follow the rule; delete them from ArchitectureAllowlist:\n    \(stale.joined(separator: "\n    "))")
    }

    private static let sharedLayers: Set<String> = ["Design", "Core", "Components", "Stores"]

    // MARK: Documentation

    private static var declaration: Regex<(Substring, Substring, Substring, Substring)> { #/^\s*(?:@\w+(?:\([^)]*\))?\s+)*((?:[a-z]+\s+)*?)(struct|class|enum|actor|protocol|typealias|func)\s+([^\s(<:{=]+)/# }
    private static let witnesses: Set<String> = ["body", "makeBody", "makeUIView", "updateUIView", "makeUIViewController", "updateUIViewController", "makeCoordinator", "sizeThatFits", "placeSubviews", "canInit", "canonicalRequest", "startLoading", "stopLoading", "photoOutput", "numberOfPreviewItems", "previewController", "gestureRecognizer", "contextMenuInteraction", "application", "userNotificationCenter", "encode", "init", "reduce"]

    /// Whether the declaration on `lines[index]` sits inside a function's body, where it is not an export.
    private static func isLocal(_ line: String, at index: Int, in lines: [String]) -> Bool {
        var indent = line.prefix { $0 == " " }.count
        var above = index - 1
        while indent > 0, above >= 0 {
            let candidate = lines[above]
            let trimmed = candidate.trimmingCharacters(in: .whitespaces)
            let candidateIndent = candidate.prefix { $0 == " " }.count
            if !trimmed.isEmpty, !trimmed.hasPrefix("//"), candidateIndent < indent {
                if trimmed.range(of: #"(^|\s)(func|init)\b"#, options: .regularExpression) != nil { return true }
                indent = candidateIndent
            }
            above -= 1
        }
        return false
    }

    @Test func everyNonPrivateTypeAndFunctionIsDocumented() {
        var offenders: Set<String> = []
        for file in SourceTree.files {
            for (index, line) in file.lines.enumerated() {
                guard let match = try? Self.declaration.firstMatch(in: line) else { continue }
                let modifiers = match.output.1
                let kind = String(match.output.2), name = String(match.output.3)
                if Self.isLocal(line, at: index, in: file.lines) { continue }
                if modifiers.contains("private") || modifiers.contains("override") || Self.witnesses.contains(name) || line.trimmingCharacters(in: .whitespaces).hasPrefix("//") { continue }
                var above = index - 1
                while above >= 0, file.lines[above].trimmingCharacters(in: .whitespaces).hasPrefix("@") { above -= 1 }
                if above < 0 || !file.lines[above].trimmingCharacters(in: .whitespaces).hasPrefix("///") { offenders.insert("\(file.path)::\(kind) \(name)") }
            }
        }
        enforce("documentation", "put a name-first `///` comment above each non-private type and function", offenders: offenders, allowed: ArchitectureAllowlist.undocumented)
    }

    /// A non-private property whose meaning hides in its type: a flag, a callback or a counter.
    @Test func flagsCallbacksAndCountersAreDocumented() {
        let property = try! NSRegularExpression(pattern: #"^    (?:@\w+(?:\([^)]*\))?\s+)*((?:(?:public|internal|fileprivate|final|static|lazy|nonisolated|private\(set\))\s+)*)(?:let|var)\s+(\w+)\s*(?::\s*([^={]+?))?\s*(?:=|\{|$)"#)
        let wrappers = ["@State", "@Environment", "@Binding", "@ViewBuilder", "@FocusState", "@Bindable", "@Namespace"]
        var offenders: Set<String> = []
        for file in SourceTree.files(in: ["Stores", "Components", "Core"]) {
            for (index, line) in file.lines.enumerated() {
                guard let match = property.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)), match.range(at: 3).location != NSNotFound else { continue }
                let head = String(line[..<line.index(line.startIndex, offsetBy: match.range(at: 1).location + match.range(at: 1).length)])
                let type = (line as NSString).substring(with: match.range(at: 3)).trimmingCharacters(in: .whitespaces)
                let name = (line as NSString).substring(with: match.range(at: 2))
                if (head.contains("private") && !head.contains("private(set)")) || wrappers.contains(where: line.contains) || name == "body" || name == "id" { continue }
                let owner = file.lines[..<index].last { $0.range(of: #"^(?:@\w+\s+)*(?:\w+\s+)*(struct|class|enum|actor|extension)\s"#, options: .regularExpression) != nil }
                if owner?.hasPrefix("private") == true || owner?.hasPrefix("fileprivate") == true { continue }
                guard type == "Bool" || type.contains("->") || type == "Int" || type == "Int?" || type == "Double" else { continue }
                var above = index - 1
                while above >= 0, file.lines[above].trimmingCharacters(in: .whitespaces).hasPrefix("@") { above -= 1 }
                if above < 0 || !file.lines[above].trimmingCharacters(in: .whitespaces).hasPrefix("///") { offenders.insert("\(file.path):\(index + 1) \(name)") }
            }
        }
        #expect(offenders.isEmpty, "put a `///` comment on each flag, callback and counter that says what it means:\n    \(offenders.sorted().joined(separator: "\n    "))")
    }

    // MARK: Design

    @Test func fixedFontsLiveOnlyInDesign() {
        let offenders = SourceTree.files.filter { $0.layer != "Design" }.flatMap { file in
            file.code.enumerated().filter { $0.element.contains(".system(size:") }.map { "\(file.path):\($0.offset + 1)" }
        }
        #expect(offenders.isEmpty, "use a text style, or Font.fitted for text that follows a frame:\n    \(offenders.joined(separator: "\n    "))")
    }

    /// Every section is the one shared SectionHeader: no page sets a section title's or count's font itself, and there is no
    /// second (small-caps) section role.
    @Test func everySectionIsTheSharedSectionHeader() {
        let offenders = SourceTree.files(in: ["Features", "Components"]).filter { !$0.path.hasSuffix("SectionHeader.swift") }.flatMap { file in
            file.code.enumerated().filter { line in
                [".sectionTitle", ".sectionCount", ".groupLabel(", ".title2.weight(.bold)", ".tracking(1.4)"].contains { line.element.contains($0) }
            }.map { "\(file.path):\($0.offset + 1)" }
        }
        #expect(offenders.isEmpty, "use SectionHeader for a section:\n    \(offenders.joined(separator: "\n    "))")
    }

    /// Every hold menu is a HoldCell, so every hold lifts on the same card and offers its lines to VoiceOver.
    @Test func everyHoldMenuIsAHoldCell() {
        let offenders = SourceTree.files(in: ["App", "Features", "Components"]).flatMap { file in
            file.code.enumerated().filter { $0.element.contains(".contextMenu {") || $0.element.contains(".contextMenu(") }.map { "\(file.path):\($0.offset + 1)" }
        }
        #expect(offenders.isEmpty, "use HoldCell with HoldItem sections for a hold menu:\n    \(offenders.joined(separator: "\n    "))")
    }

    /// Nothing draws a toast: the place of action says each outcome inline.
    @Test func thereAreNoToasts() {
        let offenders = SourceTree.files.flatMap { file in
            file.code.enumerated().filter { line in ["Toast(", "Toaster", ".toasts(", "ToastStack"].contains { line.element.contains($0) } }.map { "\(file.path):\($0.offset + 1)" }
        }
        #expect(offenders.isEmpty, "say the outcome inline instead of a toast:\n    \(offenders.joined(separator: "\n    "))")
    }

    /// No row or section says None: an empty section is left out (ListedSection), and a picker's own "None" choice is a tag.
    @Test func noSectionSaysNone() {
        let offenders = SourceTree.files.flatMap { file in
            file.lines.enumerated().filter { $0.element.contains("\"None\"") && !$0.element.contains(".tag(") }.map { "\(file.path):\($0.offset + 1)" }
        }
        #expect(offenders.isEmpty, "leave an empty section or row out instead of saying None:\n    \(offenders.joined(separator: "\n    "))")
    }

    @Test func reduceMotionIsReadOnlyInDesign() {
        let offenders = SourceTree.files.filter { $0.layer != "Design" }.flatMap { file in
            file.code.enumerated().filter { $0.element.contains("accessibilityReduceMotion") }.map { "\(file.path):\($0.offset + 1)" }
        }
        #expect(offenders.isEmpty, "read Reduce Motion through @ReducedMotion, .dadiAnimation or .ambient:\n    \(offenders.joined(separator: "\n    "))")
    }

    /// A value-driven animation goes through `.dadiAnimation`, so Reduce Motion stands it still in the one shared place.
    @Test func animationsRespectReduceMotion() {
        let offenders = SourceTree.files.filter { $0.layer != "Design" }.flatMap { file in
            file.code.enumerated().filter { $0.element.contains(".animation(") && $0.element.contains("value:") && !$0.element.contains("dadiAnimation") }.map { "\(file.path):\($0.offset + 1)" }
        }
        #expect(offenders.isEmpty, "use .dadiAnimation(_:value:) so Reduce Motion is respected:\n    \(offenders.joined(separator: "\n    "))")
    }

    /// A transition that moves or scales is `.drift`, which is only a fade under Reduce Motion.
    @Test func movementTransitionsGoThroughDrift() {
        let offenders = SourceTree.files.filter { $0.layer != "Design" }.flatMap { file in
            file.code.enumerated().filter { line in
                line.element.contains("transition") || line.element.contains("insertion:") || line.element.contains("removal:")
            }.filter { line in [".move(edge", ".scale(scale", ".scale.", ".scale)", ".offset(", ".push(", ".slide"].contains { line.element.contains($0) } }.map { "\(file.path):\($0.offset + 1)" }
        }
        #expect(offenders.isEmpty, "use .transition(.drift(...)) so Reduce Motion drops the movement:\n    \(offenders.joined(separator: "\n    "))")
    }

    /// The whole numbers standing alone in `text`, not part of a name or a decimal.
    private static func numbers(in text: String) -> [Int] {
        let regex = try! NSRegularExpression(pattern: #"(?<![\w.])\d+(?![\w.])"#)
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { Int((text as NSString).substring(with: $0.range)) }
    }

    @Test func spacingComesFromTheScale() {
        let calls = try! NSRegularExpression(pattern: #"(?:\.padding\(([^()]*)\)|spacing: (\d+))"#)
        let offenders = SourceTree.files.filter { $0.layer != "Design" }.flatMap { file in
            file.code.enumerated().filter { _, line in
                calls.matches(in: line, range: NSRange(line.startIndex..., in: line)).contains { match in
                    (1...2).contains { group in
                        let range = match.range(at: group)
                        return range.location != NSNotFound && Self.numbers(in: (line as NSString).substring(with: range)).contains { (4...32).contains($0) }
                    }
                }
            }.map { "\(file.path):\($0.offset + 1)" }
        }
        #expect(offenders.isEmpty, "use Spacing.x1...x8 (multiples of 4 pt) for padding and stack gaps:\n    \(offenders.joined(separator: "\n    "))")
    }

    // MARK: Size

    /// A view file past this many lines needs a reason to be, listed in `ArchitectureAllowlist.longFiles` at its current length.
    static let lineLimit = 300

    @Test func viewFilesStayUnderTheLineLimit() {
        var offenders: Set<String> = []
        for file in SourceTree.files(in: ["App", "Features", "Components"]) where file.lines.count > Self.lineLimit {
            let limit = ArchitectureAllowlist.longFiles[file.path] ?? Self.lineLimit
            if file.lines.count > limit { offenders.insert("\(file.path) is \(file.lines.count) lines, over \(limit)") }
        }
        #expect(offenders.isEmpty, "split the file by domain, or it may not grow past its allowlisted length:\n    \(offenders.sorted().joined(separator: "\n    "))")
        let stale = ArchitectureAllowlist.longFiles.keys.filter { path in
            (SourceTree.files.first { $0.path == path }?.lines.count ?? 0) <= Self.lineLimit
        }.sorted()
        #expect(stale.isEmpty, "now within \(Self.lineLimit) lines; delete from ArchitectureAllowlist.longFiles:\n    \(stale.joined(separator: "\n    "))")
    }

    // MARK: Layers

    /// The top-level type names declared in `files`, with the file each is in; a name declared twice is left out.
    private static func topLevelTypes(in files: [SourceTree.File]) -> [String: SourceTree.File] {
        var found: [String: SourceTree.File] = [:]
        var duplicated: Set<String> = []
        for file in files {
            for line in file.lines {
                guard let match = try? #/^(?:@\w+\s+)*(?:(?:final|indirect)\s+)*(?:struct|class|enum|actor|protocol)\s+(\w+)/#.firstMatch(in: line) else { continue }
                let name = String(match.output.1)
                if found[name] != nil { duplicated.insert(name) }
                found[name] = file
            }
        }
        for name in duplicated { found[name] = nil }
        return found
    }

    @Test func sharedLayersDoNotUseFeatures() {
        let features = Self.topLevelTypes(in: SourceTree.files(in: ["Features"]))
        var offenders: Set<String> = []
        for file in SourceTree.files(in: Self.sharedLayers) {
            let code = file.code.joined(separator: "\n")
            for name in features.keys where code.contains(name) && (try? Regex("\\b\(name)\\b").firstMatch(in: code)) != nil {
                offenders.insert("\(file.path) uses \(name)")
            }
        }
        enforce("layers", "Design, Core, Components and Stores must not reach into Features; move the shared type down or pass it in", offenders: offenders, allowed: ArchitectureAllowlist.sharedUsingFeatures)
    }

    @Test func featureDomainsDoNotUseEachOther() {
        let features = Self.topLevelTypes(in: SourceTree.files(in: ["Features"]))
        var offenders: Set<String> = []
        for file in SourceTree.files(in: ["Features"]) {
            let code = file.code.joined(separator: "\n")
            for (name, home) in features where home.domain != file.domain && code.contains(name) && (try? Regex("\\b\(name)\\b").firstMatch(in: code)) != nil {
                offenders.insert("\(file.path) uses \(name) of \(home.domain ?? "")")
            }
        }
        enforce("features", "a feature composes shared components; promote what two features share to Components or Stores", offenders: offenders, allowed: ArchitectureAllowlist.featuresUsingFeatures)
    }

    @Test func lowerLayersDoNotUseTheOnesAboveThem() {
        let above = Self.topLevelTypes(in: SourceTree.files(in: ["Components", "Stores", "Features", "App"]))
        var offenders: Set<String> = []
        for file in SourceTree.files(in: ["Design", "Types", "Core"]) {
            let code = file.code.joined(separator: "\n")
            for (name, home) in above where code.contains(name) && (try? Regex("\\b\(name)\\b").firstMatch(in: code)) != nil {
                offenders.insert("\(file.path) uses \(name) of \(home.layer)")
            }
        }
        #expect(offenders.isEmpty, "Design, Types and Core are the foundation: they use nothing from Components, Stores, Features or App:\n    \(offenders.sorted().joined(separator: "\n    "))")
    }

    @Test func foundationLayersImportNoSwiftUI() {
        let offenders = SourceTree.files(in: ["Types", "Core"]).filter { $0.code.contains { $0.hasPrefix("import SwiftUI") } }.map(\.path)
        #expect(offenders.isEmpty, "Types and Core hold no views:\n    \(offenders.joined(separator: "\n    "))")
    }

    @Test func featuresAndComponentsReachServicesOnlyThroughStores() {
        let clients = try! NSRegularExpression(pattern: #"\b(HathClient|YaadClient|NasClient|ChaaviClient|GharClient|ServiceClient|Services)\b"#)
        var offenders: Set<String> = []
        for file in SourceTree.files(in: ["Features", "Components"]) {
            let code = file.code.joined(separator: "\n")
            if clients.firstMatch(in: code, range: NSRange(code.startIndex..., in: code)) != nil { offenders.insert(file.path) }
        }
        enforce("stores", "a view reads and writes through the store of its domain, never a client", offenders: offenders, allowed: ArchitectureAllowlist.featuresUsingClients)
    }

    @Test func viewFilesDoNoNetworking() {
        let networking = try! NSRegularExpression(pattern: #"\b(URLRequest|JSONDecoder|JSONEncoder|URLSessionConfiguration)\b|URLSession\("#)
        let offenders = SourceTree.files(in: ["App", "Features", "Components"]).filter { file in
            let code = file.code.joined(separator: "\n")
            return networking.firstMatch(in: code, range: NSRange(code.startIndex..., in: code)) != nil
        }.map(\.path)
        #expect(offenders.isEmpty, "requests and decoding belong to Core's clients, reached through a store:\n    \(offenders.joined(separator: "\n    "))")
    }

    @Test func nothingUsesTheApp() {
        let app = Self.topLevelTypes(in: SourceTree.files(in: ["App"]))
        var offenders: Set<String> = []
        for file in SourceTree.files where file.layer != "App" {
            let code = file.code.joined(separator: "\n")
            for name in app.keys where code.contains(name) && (try? Regex("\\b\(name)\\b").firstMatch(in: code)) != nil {
                offenders.insert("\(file.path) uses \(name)")
            }
        }
        #expect(offenders.isEmpty, "App is the shell that assembles the features; nothing below it may use it:\n    \(offenders.sorted().joined(separator: "\n    "))")
    }

    @Test func typesAreContractsOnly() {
        let offenders = Set(SourceTree.files(in: ["Types"]).filter { $0.code.contains { $0.hasPrefix("import SwiftUI") || $0.hasPrefix("import UIKit") } }.map(\.path))
        #expect(offenders.isEmpty, "Types holds contracts the watch also compiles; no UI imports:\n    \(offenders.sorted().joined(separator: "\n    "))")
    }

    // MARK: Layout and naming

    @Test func foldersFollowTheLayout() {
        let layers: Set<String> = ["Design", "Core", "Components", "Stores", "Features", "Types", "App"]
        let stray = SourceTree.files.filter { !layers.contains($0.layer) }.map(\.path)
        #expect(stray.isEmpty, "Swift files belong in Design, Core, Components, Stores, Features, Types or App:\n    \(stray.joined(separator: "\n    "))")
        let deep = SourceTree.files(in: ["Features"]).filter { $0.path.split(separator: "/").count != 3 }.map(\.path)
        #expect(deep.isEmpty, "Features/<Domain>/File.swift, one folder deep:\n    \(deep.joined(separator: "\n    "))")
    }

    @Test func storesAreObservableClasses() {
        let offenders = SourceTree.files(in: ["Stores"]).filter { file in
            !file.code.contains { $0.contains("@Observable") || $0.contains("@MainActor") }
        }.map(\.path)
        #expect(offenders.isEmpty, "Stores holds the domain @MainActor classes:\n    \(offenders.joined(separator: "\n    "))")
    }

    @Test func aFileDeclaresATypeNamedLikeItself() {
        var offenders: Set<String> = []
        for file in SourceTree.files {
            let stem = String(file.name.dropLast(".swift".count))
            let declared = file.code.contains { line in
                (try? #/^\s*(?:@\w+(?:\([^)]*\))?\s+)*(?:(?:public|internal|private|fileprivate|final|indirect)\s+)*(?:struct|class|enum|actor|protocol|typealias|extension)\s+(\w+)/#.firstMatch(in: line))
                    .map { stem.hasPrefix(String($0.output.1)) || String($0.output.1).hasPrefix(stem) } ?? false
            }
            if !declared { offenders.insert(file.path) }
        }
        enforce("naming", "name a file after the main type or extension it declares", offenders: offenders, allowed: ArchitectureAllowlist.filesNamedUnlikeTheirTypes)
    }

    // MARK: Logging

    /// How dadi is reached is one build-time choice: only Engine.swift reads the flag, and only the engine files name an engine.
    @Test func theEngineIsChosenInOnePlace() {
        let engineFiles: Set<String> = ["Core/Connection/Engine.swift", "Core/Connection/TunnelEngine.swift", "Core/Connection/InAppNode.swift"]
        let flag = SourceTree.files.filter { $0.path != "Core/Connection/Engine.swift" && $0.code.contains { $0.contains("DADI_VPN") } }.map(\.path)
        let naming = SourceTree.files.filter { !engineFiles.contains($0.path) && $0.code.contains { $0.contains("TunnelEngine") || $0.contains("InAppNode") } }.map(\.path)
        #expect(flag.isEmpty && naming.isEmpty, "reach dadi through `Engine`; the flag and the engines stay in Core/Connection:\n    \((flag + naming).joined(separator: "\n    "))")
    }

    @Test func noPrintStatements() {
        let offenders = SourceTree.files.flatMap { file in
            file.code.enumerated().filter { $0.element.contains("print(") && !$0.element.contains("fingerprint(") }.map { "\(file.path):\($0.offset + 1)" }
        }
        #expect(offenders.isEmpty, "log through os.Logger, not print:\n    \(offenders.joined(separator: "\n    "))")
    }
}
