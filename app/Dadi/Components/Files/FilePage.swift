import PDFKit
import QuickLook
import SwiftUI

/// FilePage draws one file in the file popover as what it is: Markdown through the thread's own renderer, so a report
/// reads like a message; code as numbered lines in the colours code has in chat, wrapping or scrolling sideways as
/// `wraps` says; other text as lines that wrap; and everything else in the system's previewer. A link to lines
/// (`#L40-L52`) opens at them, washed in sage.
struct FilePage: View {
    let content: FileContent
    let link: FileLink
    /// Whether code wraps at the popover's edge or keeps its lines and scrolls sideways.
    var wraps = true
    /// The words being looked for, washed wherever they stand.
    var query = ""
    /// The match on show, which the page scrolls to and washes more strongly.
    var found: FindMatch?

    @Environment(\.colorScheme) private var scheme
    /// The width of one column of code, which a wrapped line's indent is counted in.
    @ScaledMetric(relativeTo: .callout) private var column: CGFloat = 9.64
    /// The page's width, of which a wrapped line's indent takes at most ``indentShare``.
    @State private var width: CGFloat = 390

    /// The most of the page's width an indent takes, so most of it is left to the code at any text size.
    static let indentShare = 0.3

    var body: some View {
        switch content {
        case .markdown(let blocks):
            ScrollViewReader { proxy in
                ScrollView {
                    MessageText(blocks: blocks, lazy: true, query: query.trimmingCharacters(in: .whitespaces), current: found)
                        .textSelection(.enabled)
                        .padding(Spacing.x4)
                        .frame(maxWidth: 760, alignment: .leading)
                        .frame(maxWidth: .infinity)
                }
                .onChange(of: found) { if let found { proxy.scrollTo(found.unit, anchor: .center) } }
            }
        case .lines(let lines, let language):
            let code = language != nil, wrapping = wraps || !code
            ScrollViewReader { proxy in
                ScrollView(wrapping ? .vertical : [.vertical, .horizontal]) {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(lines) { line in row(line, code: code, wrapping: wrapping, numbers: String(lines.count).count) }
                    }
                    .padding(.vertical, Spacing.x3)
                    .frame(maxWidth: wrapping ? .infinity : nil, alignment: .leading)
                }
                .onAppear { if let first = link.lines?.lowerBound { proxy.scrollTo(first, anchor: .top) } }
                .onChange(of: found) { if let found { proxy.scrollTo(found.unit, anchor: .center) } }
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            }
            .accessibilityIdentifier("file-lines")
        case .tooBig(let size):
            ContentUnavailableView {
                Label("Too large to show", systemImage: "doc.text")
            } description: {
                Text("\(link.name) is \(ByteCountFormatter.string(fromByteCount: size, countStyle: .file)). Text is drawn up to 2 MB.")
            }
        case .pdf(let url):
            PDFPage(url: url).ignoresSafeArea(edges: .bottom)
        case .preview(let url):
            QuickLookPreview(url: url).ignoresSafeArea(edges: .bottom)
        }
    }

    /// One line: its number in a column `numbers` digits wide when the file is code, then its text.
    private func row(_ line: FileContent.Line, code: Bool, wrapping: Bool, numbers: Int) -> some View {
        let whole = scheme == .dark ? line.dark : line.light
        // A wrapped line of code hangs under its own first letter: its opening spaces become the row's indent.
        let indent = code && wrapping ? FileContent.indent(of: whole) : 0
        let text = indent > 0 ? AttributedString(whole[whole.characters.index(whole.startIndex, offsetBy: whole.characters.prefix { $0 == " " || $0 == "\t" }.count)...]) : whole
        return HStack(alignment: .firstTextBaseline, spacing: Spacing.x3) {
            if code {
                // The gutter is as wide as the file's widest number at this text size.
                Text(String(repeating: "8", count: numbers)).hidden()
                    .overlay(alignment: .trailing) { Text(String(line.id)).foregroundStyle(.inkFaint).fixedSize() }
                    .font(.caption.monospacedDigit()).lineLimit(1).fixedSize()
                    .accessibilityHidden(true)
            }
            (text.characters.isEmpty ? Text(verbatim: " ") : Text(FindMatch.washed(text, query.trimmingCharacters(in: .whitespaces), current: found?.unit == line.id ? found?.index : nil)))
                .font(code ? .callout.monospaced() : .body)
                .typesettingLanguage(.explicit(Locale.Language(identifier: MessageBlock.codeLanguage)), isEnabled: code)
                .foregroundStyle(.ink)
                .textSelection(.enabled)
                .fixedSize(horizontal: !wrapping, vertical: true)
                .frame(maxWidth: wrapping ? .infinity : nil, alignment: .leading)
                .padding(.leading, min(CGFloat(indent) * column, width * Self.indentShare))
        }
        .padding(.vertical, code ? 1.5 : 2)
        .padding(.horizontal, Spacing.x4)
        .background(link.lines?.contains(line.id) == true ? Color.sage.opacity(0.24) : .clear)
    }
}

/// A PDF's pages in PDFKit's own view, fitted to the width, on the popover's surface.
private struct PDFPage: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.backgroundColor = .clear
        view.document = PDFDocument(url: url)
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {}
}

/// QuickLook's own preview of one file, filling its space.
private struct QuickLookPreview: UIViewControllerRepresentable {
    let url: URL

    func makeCoordinator() -> Source { Source(url: url) }

    func makeUIViewController(context: Context) -> QLPreviewController {
        let controller = QLPreviewController()
        controller.dataSource = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: QLPreviewController, context: Context) {}

    /// The one file a QuickLook controller previews.
    final class Source: NSObject, QLPreviewControllerDataSource {
        let url: URL

        init(url: URL) { self.url = url }

        func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }

        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> any QLPreviewItem { url as NSURL }
    }
}
