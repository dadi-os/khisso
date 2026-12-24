import SwiftUI

/// The latest agent threads: a working or waiting agent says so in place of its last line. A thread opens on its latest
/// message with a dictated reply.
struct AgentsPage: View {
    let store: WatchStore

    var body: some View {
        NavigationStack {
            List(store.snapshot?.threads ?? []) { thread in
                NavigationLink(value: thread) {
                    Row(thread: thread)
                }
            }
            .overlay {
                if store.snapshot == nil {
                    Text("Open dadi on your iPhone to bring your agents here.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
            }
            .navigationTitle("Agents")
            .navigationDestination(for: WatchSnapshot.Thread.self) { thread in
                ThreadPage(store: store, thread: thread)
            }
        }
    }
}

private struct Row: View {
    let thread: WatchSnapshot.Thread

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 6) {
                NameStatus(state: thread.state, font: .footnote.weight(.semibold), markScale: 0.6) {
                    Text(thread.name).font(.footnote.weight(.semibold)).lineLimit(2)
                }
                if thread.unread > 0 {
                    Spacer(minLength: 2)
                    UnreadBubble(count: thread.unread)
                }
            }
            if thread.state != .idle {
                Text(thread.activity ?? thread.state.label)
                    .font(.caption2)
                    .foregroundStyle(thread.state == .working ? Color.sage : .tide)
                    .lineLimit(2)
            } else {
                Text((thread.fromUser ? "You: " : "") + Agent.preview(thread.lastMessage))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(thread.name)
        .accessibilityValue(spoken)
    }

    /// What VoiceOver says after the name: the state and what it is doing, the unread count, else the last message.
    private var spoken: String {
        var parts: [String] = []
        if thread.state != .idle {
            parts.append(thread.state.words)
            if let activity = thread.activity, activity != thread.state.label { parts.append(activity) }
        }
        if thread.unread > 0 {
            parts.append(thread.unread == 1 ? "1 unread reply" : "\(thread.unread) unread replies")
        } else if thread.state == .idle {
            parts.append((thread.fromUser ? "You: " : "") + Agent.preview(thread.lastMessage))
        }
        return parts.joined(separator: ", ")
    }
}

/// One thread on the wrist: the latest message and a dictated reply.
private struct ThreadPage: View {
    let store: WatchStore
    let thread: WatchSnapshot.Thread

    @State private var outcome: String?
    @State private var sending = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                if thread.state != .idle {
                    Text(thread.activity ?? thread.state.label).font(.caption.weight(.semibold)).foregroundStyle(thread.state == .working ? Color.sage : .tide)
                }
                Text(thread.lastAt, format: .relative(presentation: .named))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(thread.fromUser ? .secondary : .primary)
                TextFieldLink(prompt: Text("Reply to \(thread.name)")) {
                    Label(sending ? "Sending…" : "Reply", systemImage: "mic.fill")
                        .frame(maxWidth: .infinity)
                } onSubmit: { words in
                    sending = true
                    store.reply(words, to: thread.agentId) { error in
                        sending = false
                        outcome = error ?? "Sent"
                    }
                }
                .tint(.sageDeep)
                .disabled(sending)
                if let outcome {
                    Text(outcome).font(.caption2).foregroundStyle(outcome == "Sent" ? .sage : .danger)
                }
            }
        }
        .navigationTitle(thread.name)
    }

    /// The latest message with its inline markdown, and its math read as
    /// Unicode since the watch cannot typeset it.
    private var message: AttributedString {
        let text = UnicodeMath.text(thread.lastMessage)
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace, failurePolicy: .returnPartiallyParsedIfPossible)
        do {
            return try AttributedString(markdown: (thread.fromUser ? "You: " : "") + text, options: options)
        } catch {
            return AttributedString(text)
        }
    }
}
