import SwiftUI

/// One tool call of a wake as a compact line (its name, its target, and running, error or cut short at the end) that opens on
/// its own to its input and result, and fetches the full result of a cut-short one when asked.
struct WakeCallRow: View {
    /// The agent whose log holds the full result.
    let agentId: String
    let call: WakeToolCall

    @Environment(AgentsStore.self) private var agents

    /// Where the full result stands once asked for.
    private enum Full {
        case idle, loading
        case loaded(String)
        case failed(String)
    }

    @State private var open = false
    @State private var full = Full.idle

    var body: some View {
        SheetDisclosure(open: open, toggle: { open.toggle() }, compact: true) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.x2) {
                Text(call.name).font(.caption.monospaced()).foregroundStyle(call.result?.isError == true ? Color.lateInk : .ink).lineLimit(1).fixedSize()
                Text(WakeFormat.target(call.input)).font(.caption2.monospaced()).foregroundStyle(.inkMuted).lineLimit(1)
                Spacer(minLength: 0)
                state.font(.caption2)
            }
        } content: {
            details
        }
    }

    @ViewBuilder
    private var state: some View {
        if call.result == nil {
            Text("running").foregroundStyle(.sageText)
        } else if call.result?.isError == true {
            Text("error").foregroundStyle(.lateInk)
        } else if call.result?.truncated == true {
            Text("cut short").foregroundStyle(.inkFaint)
        }
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: Spacing.x2) {
            block("INPUT", text: WakeFormat.pretty(call.input))
            if let result = call.result {
                block(result.truncated ? "RESULT (FIRST \(result.content.count) OF \(result.chars) CHARACTERS)" : "RESULT", text: WakeFormat.pretty(text: result.content), failed: result.isError)
                if result.truncated, let logId = call.logId, case .idle = full {
                    Button("Show full result") { Task { await load(logId) } }
                        .buttonStyle(.plain)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.sageDeep)
                        .frame(minHeight: 32)
                }
            }
            switch full {
            case .idle: EmptyView()
            case .loading: ProgressView().controlSize(.small)
            case .loaded(let text): block("FULL RESULT", text: text)
            case .failed(let message): ProblemLabel(message, font: .caption)
            }
        }
    }

    private func block(_ title: String, text: String, failed: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption2.weight(.semibold)).tracking(1).foregroundStyle(.inkFaint)
            Text(text)
                .font(.caption2.monospaced())
                .foregroundStyle(failed ? Color.lateInk : .ink)
                .textSelection(.enabled)
        }
    }

    private func load(_ logId: String) async {
        full = .loading
        do {
            full = .loaded(WakeFormat.pretty(text: WakeFormat.rawContent(try await agents.log(agentId: agentId, logId: logId))))
        } catch is CancellationError {
            full = .idle
        } catch {
            full = .failed(error.localizedDescription)
        }
    }
}
