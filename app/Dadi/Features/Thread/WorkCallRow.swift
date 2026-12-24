import SwiftUI

/// One tool call of a work block as a flat disclosure row: the tool's name, a one-line summary of what it acted on (its most telling
/// argument, cut in the middle) and a quiet result state (the working mark while it runs, a check when done, error or cut
/// short). Opened, its input as label and value rows and its result in a monospaced block that scrolls inside a bounded
/// height, with a note when Hath cut it short and the full result fetched on request; errors read in the late tone. A long
/// press copies the input or the result.
struct WorkCallRow: View {
    /// The agent whose log holds the full result.
    let agentId: String
    let call: WorkToolCall

    @Environment(AgentsStore.self) private var agents

    /// Where the full result stands once asked for.
    private enum Full {
        case idle, loading
        case loaded(String)
        case failed(String)
    }

    /// The tallest a result block grows before it scrolls inside.
    private static let resultHeight: CGFloat = 220
    /// The narrowest the call's target may be and still show; any narrower and the row leaves it out.
    private static let targetMinimum: CGFloat = 56

    @State private var open = false
    @State private var full = Full.idle

    private var failed: Bool { call.result?.isError == true }

    var body: some View {
        SheetDisclosure(open: open, toggle: { open.toggle() }, compact: true, menu: menu) {
            // The target shows only while a few characters of it fit; at the largest sizes the row keeps name and state.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: Spacing.x2) {
                    name
                    Text(WorkFormat.target(call.input)).font(.caption).foregroundStyle(.inkMuted).lineLimit(1).truncationMode(.middle)
                        .frame(minWidth: Self.targetMinimum, idealWidth: Self.targetMinimum, maxWidth: .infinity, alignment: .leading)
                    state.lineLimit(1).fixedSize()
                }
                HStack(alignment: .center, spacing: Spacing.x2) {
                    name
                    Spacer(minLength: 0)
                    state.lineLimit(1).fixedSize()
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(call.name), \(WorkFormat.target(call.input)), \(stateWords)")
        } content: {
            details
        }
    }

    /// Holding the row offers its input and, once it has one, its result (the full one when fetched).
    private var menu: [[HoldItem]] {
        let input = WorkFormat.pretty(call.input)
        let result = call.result.map { loadedText ?? $0.content }
        return [[HoldItem(title: "Copy input", symbol: "doc.on.doc") { UIPasteboard.general.string = input; Health.shared.say("Copied") }]
            + (result.map { text in [HoldItem(title: "Copy result", symbol: "doc.on.doc") { UIPasteboard.general.string = text; Health.shared.say("Copied") }] } ?? [])]
    }

    private var name: some View {
        Text(call.name).font(.caption.monospaced().weight(.semibold)).foregroundStyle(failed ? Color.lateInk : .ink).lineLimit(1).fixedSize()
    }

    @ViewBuilder
    private var state: some View {
        if call.result == nil {
            ProcessingMark(scale: 0.55)
        } else if failed {
            Text("error").font(.caption2).foregroundStyle(.lateInk)
        } else if call.result?.truncated == true {
            Text("cut short").font(.caption2).foregroundStyle(.inkFaint)
        } else {
            Image(systemName: "checkmark").font(.caption2.weight(.semibold)).foregroundStyle(.inkFaint)
        }
    }

    private var stateWords: String {
        if call.result == nil { return "running" }
        if failed { return "error" }
        return call.result?.truncated == true ? "done, cut short" : "done"
    }

    private var loadedText: String? {
        if case .loaded(let text) = full { return text }
        return nil
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: Spacing.x3) {
            let fields = WorkFormat.fields(call.input)
            if !fields.isEmpty {
                VStack(alignment: .leading, spacing: Spacing.x1) {
                    ForEach(fields, id: \.label) { field in
                        VStack(alignment: .leading, spacing: 0) {
                            Text(field.label).font(.caption2).foregroundStyle(.inkFaint)
                            Text(field.value).font(.caption).foregroundStyle(.ink).textSelection(.enabled)
                        }
                    }
                }
            }
            if let result = call.result {
                VStack(alignment: .leading, spacing: Spacing.x1) {
                    Text(result.truncated ? "Result, first \(result.content.count) of \(result.chars) characters" : "Result")
                        .font(.caption2).foregroundStyle(.inkFaint)
                    ScrollView {
                        Text(loadedText ?? WorkFormat.pretty(text: result.content))
                            .font(.caption2.monospaced())
                            .foregroundStyle(failed ? Color.lateInk : .ink)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(Spacing.x2)
                    }
                    .frame(maxHeight: Self.resultHeight)
                    .fixedSize(horizontal: false, vertical: true)
                    .background(Color.ink.opacity(0.04), in: .rect(cornerRadius: Radius.chip, style: .continuous))
                    if result.truncated, let logId = call.logId {
                        switch full {
                        case .idle:
                            Button("Show full result") { Task { await load(logId) } }
                                .buttonStyle(.plain).font(.caption.weight(.semibold)).foregroundStyle(.sageDeep).frame(minHeight: 32)
                        case .loading: ProgressView().controlSize(.small)
                        case .loaded: EmptyView()
                        case .failed(let message): ProblemLabel(message, font: .caption)
                        }
                    }
                }
            }
        }
    }

    private func load(_ logId: String) async {
        full = .loading
        do {
            full = .loaded(WorkFormat.pretty(text: WorkFormat.rawContent(try await agents.log(agentId: agentId, logId: logId))))
        } catch is CancellationError {
            full = .idle
        } catch {
            full = .failed(error.localizedDescription)
        }
    }
}
