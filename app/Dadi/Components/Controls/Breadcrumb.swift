import SwiftUI

/// One step of a `Breadcrumb`.
struct BreadcrumbStep: Identifiable {
    let id: String
    let label: String
    /// An SF Symbol before the label: a vault, a home, a folder.
    var icon: String?
    /// Opens this step. Left out, the step is plain text. The last step is always plain: it is where the person already is.
    var action: (() -> Void)?
}

/// The one path or hierarchy header, as thaali's Breadcrumb: steps separated by chevrons, the last the current place and not a
/// control, earlier ones quiet buttons with a press wash. Long labels truncate; when the trail is narrower than its steps the
/// middle folds into one ellipsis menu that keeps the first step and the last few. VoiceOver reads it as a breadcrumb trail.
struct Breadcrumb: View {
    /// The path from the outermost step to the current one, in order.
    let steps: [BreadcrumbStep]
    /// The accessible name of the trail.
    var label = "Breadcrumb"

    @State private var width: CGFloat = 0
    @State private var picks = 0
    @ScaledMetric(relativeTo: .subheadline) private var room: CGFloat = 90
    @ScaledMetric(relativeTo: .subheadline) private var labelMax: CGFloat = 200

    /// Which steps of a trail of `count` stay when only `fits` of them fit: the first and the last `fits - 1`, the middle folded into
    /// one ellipsis. Nothing folds when they all fit; the first and the current step always show.
    static func collapse(_ count: Int, fits: Int) -> (head: Int, tail: Int) {
        let shown = max(2, fits)
        return count <= shown ? (count, 0) : (1, shown - 1)
    }

    var body: some View {
        let (head, tail) = width == 0 ? (steps.count, 0) : Self.collapse(steps.count, fits: Int(width / room))
        let hidden = Array(steps[head..<(steps.count - tail)])
        HStack(spacing: Spacing.x1) {
            ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
                if index < head || index >= steps.count - tail {
                    if index > 0 { chevron }
                    if index == steps.count - tail && !hidden.isEmpty {
                        fold(hidden)
                        chevron
                    }
                    self.step(step, current: index == steps.count - 1)
                }
            }
            Spacer(minLength: 0)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .sensoryFeedback(.pick, trigger: picks)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }

    private var chevron: some View {
        Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(.inkFaint).accessibilityHidden(true)
    }

    private func fold(_ hidden: [BreadcrumbStep]) -> some View {
        Menu {
            ForEach(hidden) { step in
                Button { picks += 1; step.action?() } label: { Label(step.label, systemImage: step.icon ?? "folder") }
                    .disabled(step.action == nil)
            }
        } label: {
            Image(systemName: "ellipsis").font(.subheadline.weight(.semibold)).foregroundStyle(.inkMuted).frame(minWidth: Spacing.x8, minHeight: Spacing.x8)
        }
        .buttonStyle(BreadcrumbPress())
        .accessibilityLabel("\(hidden.count) more steps")
    }

    @ViewBuilder
    private func step(_ step: BreadcrumbStep, current: Bool) -> some View {
        let content = HStack(spacing: Spacing.x1) {
            if let icon = step.icon { Image(systemName: icon).font(.footnote).accessibilityHidden(true) }
            WidthCap(cap: current ? labelMax : room) { Text(step.label).lineLimit(1).truncationMode(.tail) }
        }
        .font(.subheadline.weight(current ? .semibold : .regular))
        .padding(.horizontal, Spacing.x1)
        .frame(minHeight: Spacing.x8)
        if current {
            content.foregroundStyle(.ink).layoutPriority(1).accessibilityAddTraits(.isSelected).accessibilityHint("Current place")
        } else if let action = step.action {
            Button { picks += 1; action() } label: { content.foregroundStyle(.inkMuted).contentShape(.rect) }
                .buttonStyle(BreadcrumbPress())
        } else {
            content.foregroundStyle(.inkMuted)
        }
    }
}

/// The press wash of a breadcrumb step, also shown under a pointer.
private struct BreadcrumbPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(Color.ink.opacity(configuration.isPressed ? 0.08 : 0), in: .rect(cornerRadius: Radius.chip, style: .continuous))
            .contentShape(.hoverEffect, .rect(cornerRadius: Radius.chip, style: .continuous))
            .hoverEffect()
            .dadiAnimation(Motion.fast, value: configuration.isPressed)
    }
}

/// Sizes its one child to its own text up to `cap` points wide, so a long label truncates there and a short one stays short.
private struct WidthCap: Layout {
    let cap: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews[0].sizeThatFits(ProposedViewSize(width: min(proposal.width ?? cap, cap), height: proposal.height))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}
