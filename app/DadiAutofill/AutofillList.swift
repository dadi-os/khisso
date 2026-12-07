import SwiftUI

/// The credential list: the logins that fit the site first, then the rest, with search, in the app's text styles and spacing.
/// A pick is the host's to act on (Face ID, then the credential); Cancel is the one control iOS requires of an extension.
struct AutofillList: View {
    let model: AutofillModel
    let pick: (ChaaviItem) -> Void
    let cancel: () -> Void

    @State private var query = ""

    var body: some View {
        let shown = model.ordered(query: query)
        NavigationStack {
            List {
                if let problem = model.problem {
                    Text(problem).font(.subtext).foregroundStyle(.danger)
                }
                if !shown.matches.isEmpty {
                    Section { rows(shown.matches) }
                }
                if !shown.rest.isEmpty {
                    Section(shown.matches.isEmpty ? "" : "Other logins") { rows(shown.rest) }
                }
            }
            .listStyle(.insetGrouped)
            .overlay { unavailable(empty: shown.matches.isEmpty && shown.rest.isEmpty) }
            .navigationTitle("Chaavi")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, prompt: "Search Chaavi")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: cancel) }
            }
        }
    }

    private func rows(_ items: [ChaaviItem]) -> some View {
        ForEach(items) { item in
            Button { pick(item) } label: {
                VStack(alignment: .leading, spacing: Spacing.x1) {
                    Text(item.name).foregroundStyle(Color.primary).lineLimit(2)
                    if let line = item.summary() {
                        Text(line).font(.subtext).foregroundStyle(.inkMuted).lineLimit(1).truncationMode(.middle)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(.rect)
            }
        }
    }

    /// The loading, empty, no-match and unreachable states.
    @ViewBuilder
    private func unavailable(empty: Bool) -> some View {
        if !model.loaded && model.unreadable == nil {
            ProgressView()
        } else if let unreadable = model.unreadable, empty {
            ContentUnavailableView("Chaavi could not be read", systemImage: "exclamationmark.triangle", description: Text(unreadable))
        } else if empty, query.isEmpty {
            ContentUnavailableView("Nothing to fill", systemImage: "key.horizontal", description: Text("Chaavi has no login for this."))
        } else if empty {
            ContentUnavailableView.search(text: query)
        }
    }
}
