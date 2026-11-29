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
    let done: (_ name: String, _ chosen: [GharDevice]) async -> Bool

    @Environment(\.dismiss) private var dismiss
    @State private var chosen: Set<String> = []
    @State private var name = ""
    @State private var working = false

    var body: some View {
        let ready = !chosen.isEmpty && (naming == nil || !trimmed.isEmpty) && !working
        VStack(alignment: .leading, spacing: SheetLayout.gap) {
            SheetHeader(title: title) {
                SituationLine(tone: chosen.isEmpty ? .rest : .live, text: Self.summary(chosen: chosen.count))
            }
            if let naming {
                TextField(naming, text: $name)
                    .font(.subheadline)
                    .padding(.horizontal, Spacing.x4)
                    .frame(height: 46)
                    .overlay(Capsule().strokeBorder(Color.sageLine, lineWidth: 1))
            }
            if devices.isEmpty {
                Text("There are no other devices to choose.")
                    .font(.subheadline)
                    .foregroundStyle(.inkMuted)
            }
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(devices) { device in
                        let picked = chosen.contains(device.id)
                        Button {
                            withAnimation(Motion.snap) {
                                if picked { chosen.remove(device.id) } else { chosen.insert(device.id) }
                            }
                        } label: {
                            HStack(spacing: Spacing.x3) {
                                Image(systemName: GharLayout.symbol(device.kind, on: false))
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.inkMuted)
                                    .frame(width: 34, height: 34)
                                    .background(Color.boneDeep, in: .circle)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(device.name).font(.subheadline.weight(.semibold)).foregroundStyle(.ink)
                                    Text(device.tagNames.isEmpty ? "Untagged" : device.tagNames.joined(separator: ", ")).lineLimit(1).font(.footnote).foregroundStyle(.inkMuted)
                                }
                                Spacer()
                                Image(systemName: picked ? "checkmark.circle.fill" : "circle")
                                    .font(.title2)
                                    .foregroundStyle(picked ? Color.sageDeep : .inkFaint)
                                    .contentTransition(.symbolEffect(.replace))
                            }
                            .frame(height: 56)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .sensoryFeedback(.pick, trigger: picked)
                        SheetRule()
                    }
                }
            }
            .frame(maxHeight: 360)
            .fixedSize(horizontal: false, vertical: true)
            SheetRule()
            ActionRail(items: [.action(title: working ? "Working…" : action, symbol: nil, emphasis: true) {
                working = true
                Task {
                    let picked = devices.filter { chosen.contains($0.id) }
                    if await done(trimmed, picked) { dismiss() }
                    working = false
                }
            }])
            .disabled(!ready)
            .opacity(ready ? 1 : 0.5)
        }
        .padding(SheetLayout.inset)
        .toasts(store.toaster)
    }

    /// The header's one line: how many lights are chosen.
    static func summary(chosen: Int) -> String {
        switch chosen {
        case 0: "Choose lights"
        case 1: "1 light chosen"
        default: "\(chosen) lights chosen"
        }
    }

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
}
