import SwiftUI

/// A sheet for choosing devices: lights to add to a tag, or the lights of a
/// new tag with its name. It stays open with Ghar's reason when Ghar
/// refuses.
struct DevicePicker: View {
    let store: GharStore
    let title: String
    let action: String
    let devices: [GharDevice]
    /// The name field's prompt; nil leaves the field out.
    var naming: String?
    /// The devices ticked when the sheet opens: the Untagged group's devices when it is tagged.
    var preselected: Set<String> = []
    let done: (_ name: String, _ chosen: [GharDevice]) async -> Bool

    @Environment(\.dismiss) private var dismiss
    @State private var chosen: Set<String> = []
    @State private var name = ""
    @State private var working = false

    var body: some View {
        let ready = !chosen.isEmpty && (naming == nil || !trimmed.isEmpty) && !working
        NavigationStack {
            List {
                if let problem = store.problem { Section { ProblemLabel(problem) } }
                if let naming {
                    Section { TextField(naming, text: $name) }
                }
                Section {
                    if devices.isEmpty {
                        Text("There are no other devices to choose.").foregroundStyle(.secondary)
                    }
                    ForEach(devices) { device in
                        let picked = chosen.contains(device.id)
                        Button {
                            withAnimation(Motion.snap) {
                                if picked { chosen.remove(device.id) } else { chosen.insert(device.id) }
                            }
                        } label: {
                            HStack(spacing: Spacing.x3) {
                                Label {
                                    Text(device.name).foregroundStyle(Color.primary)
                                    Text(device.tagNames.isEmpty ? "Untagged" : device.tagNames.joined(separator: ", "))
                                } icon: {
                                    Image(systemName: GharLayout.symbol(device.kind, on: false))
                                }
                                Spacer()
                                Image(systemName: picked ? "checkmark.circle.fill" : "circle")
                                    .font(.title3)
                                    .foregroundStyle(picked ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
                                    .contentTransition(.symbolEffect(.replace))
                            }
                        }
                        .accessibilityAddTraits(picked ? .isSelected : [])
                        .sensoryFeedback(.pick, trigger: picked)
                    }
                } footer: {
                    Text(Self.summary(chosen: chosen.count))
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(working ? "Working\u{2026}" : action) {
                        working = true
                        Task {
                            let picked = devices.filter { chosen.contains($0.id) }
                            if await done(trimmed, picked) { dismiss() }
                            working = false
                        }
                    }
                    .disabled(!ready)
                }
            }
        }
        .onAppear { chosen.formUnion(preselected) }
    }

    /// The list's footer: how many lights are chosen.
    static func summary(chosen: Int) -> String {
        switch chosen {
        case 0: "Choose lights"
        case 1: "1 light chosen"
        default: "\(chosen) lights chosen"
        }
    }

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
}
