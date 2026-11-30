import SwiftUI

/// The Day's head on today: what is on now as a card in the plan's own tone (its title, where, how long is left and a
/// progress line, with the next plan and a Join button on its foot), or, between plans, what is next on glass. Tapping
/// it opens the plan. Nothing at all when nothing is on and nothing is left. Custom because Apple has no live plan card;
/// the glass, progress view and text styles are the system's.
struct NowCard: View {
    /// The plans of today Ankur keeps.
    let plans: [Plan]
    let actions: PlannerActions

    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let glance = PlannerGoTo.nowNext(plans, now: context.date)
            if let current = glance.current {
                live(current, next: glance.next, now: context.date)
            } else if let next = glance.next {
                upcoming(next, now: context.date)
            }
        }
    }

    private func live(_ plan: Plan, next: Plan?, now: Date) -> some View {
        let end = plan.endAt ?? plan.startAt
        let total = end.timeIntervalSince(plan.startAt)
        let fraction = total > 0 ? min(1, max(0, now.timeIntervalSince(plan.startAt) / total)) : 0
        let link = meetingLink(plan)
        return VStack(alignment: .leading, spacing: Spacing.x3) {
            Button { actions.sheet = .plan(plan) } label: {
                VStack(alignment: .leading, spacing: Spacing.x3) {
                    HStack(alignment: .top, spacing: Spacing.x3) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("NOW").font(.caption.weight(.heavy)).tracking(1.2).foregroundStyle(.white.opacity(0.75))
                            Text(plan.title).font(.title3.weight(.semibold)).lineLimit(2).multilineTextAlignment(.leading)
                            Text(venue(plan, until: end)).font(.subheadline).foregroundStyle(.white.opacity(0.85)).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                        if !typeSize.isAccessibilitySize {
                            VStack(spacing: 0) {
                                Text(Phrase.duration(max(0, end.timeIntervalSince(now)))).font(.headline.monospacedDigit())
                                Text("left").font(.caption2.weight(.semibold)).foregroundStyle(.white.opacity(0.8))
                            }
                        }
                    }
                    ProgressView(value: fraction).tint(.white)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            if next != nil || link != nil {
                HStack(spacing: Spacing.x2) {
                    if let next {
                        Text("Next").foregroundStyle(.white.opacity(0.75))
                        Text("\(next.title) · \(Phrase.clock(next.startAt))").lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
                    }
                    Spacer(minLength: Spacing.x2)
                    if let link { join(link) }
                }
                .font(.subheadline.weight(.semibold))
            }
        }
        .foregroundStyle(.white)
        .padding(Spacing.x4)
        .background(LinearGradient(colors: [plan.tone, plan.tone.mix(with: .black, by: 0.3)], startPoint: .topLeading, endPoint: .bottomTrailing), in: .rect(cornerRadius: 28, style: .continuous))
        .shadow(color: plan.tone.opacity(0.3), radius: 14, y: 6)
        .accessibilityElement(children: .contain)
    }

    private func upcoming(_ plan: Plan, now: Date) -> some View {
        let link = meetingLink(plan)
        return HStack(spacing: Spacing.x3) {
            Button { actions.sheet = .plan(plan) } label: {
                HStack(spacing: Spacing.x3) {
                    Capsule().fill(plan.tone).frame(width: 4)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("NEXT · \(PlanTime.status(plan, now: now, state: .next).replacingOccurrences(of: "Starts ", with: ""))")
                            .font(.caption.weight(.heavy)).tracking(0.8).foregroundStyle(.inkMuted).lineLimit(1)
                        Text(plan.title).font(.headline).foregroundStyle(.ink).lineLimit(2).multilineTextAlignment(.leading)
                        Text(venue(plan, until: nil)).font(.subheadline).foregroundStyle(.inkMuted).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .fixedSize(horizontal: false, vertical: true)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            if let link { join(link) }
        }
        .padding(Spacing.x4)
        .glassEffect(.regular, in: .rect(cornerRadius: 28, style: .continuous))
    }

    private func join(_ link: MeetingLink) -> some View {
        Button { openURL(link.url) } label: { Label("Join", systemImage: "video.fill").font(.subheadline.weight(.semibold)) }
            .buttonStyle(.glassProminent)
            .tint(.sageDeep)
            .accessibilityLabel("Join \(link.service)")
    }

    /// "Berkey Hall · room 122 · until 8:50 PM": where it is and when it ends, whichever it has.
    private func venue(_ plan: Plan, until end: Date?) -> String {
        let place = plan.place.map { spot in spot.room.map { "\(spot.title) · room \($0)" } ?? spot.title }
        if let end { return [place, "until \(Phrase.clock(end))"].compactMap { $0 }.joined(separator: " · ") }
        return place ?? plan.endAt.map { "\(Phrase.clock(plan.startAt)) – \(Phrase.clock($0))" } ?? Phrase.clock(plan.startAt)
    }
}
