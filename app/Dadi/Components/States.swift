import SwiftUI

/// The shared look for a view with nothing to show yet, matching thaali's
/// states: a still dashed ring, a caps label, and one quiet line.
struct EmptyState: View {
    let title: String
    let detail: String

    var body: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .strokeBorder(Color.sageLine, style: StrokeStyle(lineWidth: 1.5, dash: [3, 4]))
                    .frame(width: 56, height: 56)
                Circle()
                    .strokeBorder(Color.sage, lineWidth: 1.5)
                    .frame(width: 12, height: 12)
            }
            Text(title.uppercased())
                .font(.caption.weight(.semibold))
                .tracking(2)
                .foregroundStyle(.sageDeep)
            Text(detail)
                .font(.footnote)
                .foregroundStyle(.inkFaint)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 260)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// Loading rows in the shape of the list that is coming: rounded bars a light
/// sweeps across, still under Reduce Motion.
struct SkeletonRows: View {
    let count: Int
    /// Height of one row.
    var height: CGFloat = 64

    var body: some View {
        VStack(spacing: 10) {
            ForEach(0..<count, id: \.self) { _ in
                SkeletonBar(radius: Radius.panel).frame(height: height)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Loading")
    }
}

/// A problem in one line, in danger ink: what a screen says when a read or a step failed. `color` is for dark surfaces.
struct ProblemLabel: View {
    let text: String
    var font: Font = .footnote
    var color: Color = .danger

    init(_ text: String, font: Font = .footnote, color: Color = .danger) {
        self.text = text
        self.font = font
        self.color = color
    }

    var body: some View {
        Label(text, systemImage: "exclamationmark.triangle")
            .font(font)
            .foregroundStyle(color)
    }
}

/// What a list that loads from a service is showing before it has rows: still loading, failed, or loaded with nothing.
enum LoadPhase: Equatable {
    case loading
    case failed(String)
    case empty
    case ready

    /// `loaded` once the first read finished; `error` the last read's failure; `isEmpty` whether there is nothing to list.
    init(loaded: Bool, error: String?, isEmpty: Bool) {
        if let error { self = .failed(error) } else if !loaded { self = .loading } else if isEmpty { self = .empty } else { self = .ready }
    }
}

/// A list's placeholder for its phase: skeleton rows while loading, the empty state when there is nothing, and nothing once
/// there are rows. A failure is the caller's `ProblemLabel`, which sits where its screen wants it.
struct PhasePlaceholder: View {
    let phase: LoadPhase
    /// The skeleton's row count and row height.
    let rows: Int
    var rowHeight: CGFloat = 64
    let emptyTitle: String
    let emptyDetail: String
    var emptyTop: CGFloat = 40

    var body: some View {
        switch phase {
        case .loading: SkeletonRows(count: rows, height: rowHeight)
        case .empty: EmptyState(title: emptyTitle, detail: emptyDetail).padding(.top, emptyTop)
        case .failed, .ready: EmptyView()
        }
    }
}

/// The one notice for dadi being out of reach while Home stays on screen: a
/// glass pill saying what is shown is what dadi last reported, and when.
struct OfflinePill: View {
    /// When dadi stopped answering.
    let since: Date

    @State private var turning = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 8) {
            ZStack {
                Circle()
                    .strokeBorder(Color.inkFaint, style: StrokeStyle(lineWidth: 1.5, dash: [2.5, 3]))
                    .frame(width: 15, height: 15)
                    .rotationEffect(.degrees(turning ? 360 : 0))
                Circle()
                    .strokeBorder(Color.inkFaint, style: StrokeStyle(lineWidth: 1.2, dash: [1.5, 1.5]))
                    .frame(width: 5, height: 5)
            }
            Text("dadi is offline").font(.footnote.weight(.semibold)).foregroundStyle(.ink)
            TimelineView(.periodic(from: since, by: 30)) { context in
                Text("\(since, format: .relative(presentation: .named, unitsStyle: .abbreviated)) · reconnecting")
                    .font(.footnote)
                    .foregroundStyle(.inkFaint)
                    .id(context.date)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .glassEffect(.regular, in: .capsule)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.linear(duration: 24).repeatForever(autoreverses: false)) { turning = true }
        }
        .accessibilityElement(children: .combine)
    }
}

/// A dashed strip over content that is the last answer kept: what is shown is
/// what dadi last reported, and when, so old data never reads as current.
struct StaleBanner: View {
    /// When the shown data last arrived.
    let since: Date

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "clock.arrow.circlepath").font(.footnote.weight(.semibold))
            TimelineView(.periodic(from: since, by: 30)) { context in
                Text("Showing what dadi last reported \(since, format: .relative(presentation: .named, unitsStyle: .wide)).")
                    .id(context.date)
            }
            .font(.footnote)
            Spacer(minLength: 0)
        }
        .foregroundStyle(.inkMuted)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay { RoundedRectangle(cornerRadius: Radius.card, style: .continuous).strokeBorder(Color.sageLine, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])) }
        .background(.sage.opacity(0.12), in: .rect(cornerRadius: Radius.card, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// A module that did not answer while the last read stays on screen.
struct ModuleBanner: View {
    /// The module's name, as the System page lists it.
    let module: String
    /// Why it did not answer, in its own words.
    let why: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle").font(.footnote.weight(.semibold)).padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(module) is down").font(.subheadline.weight(.semibold))
                Text("\(module) did not answer: \(why.hasSuffix(".") ? why : why + ".") The last read is shown.").font(.footnote)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.danger)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.danger.opacity(0.08), in: .rect(cornerRadius: Radius.card, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// A module's stand-in for a first read that failed: the service, the HTTP
/// status when there was one, and Try again.
struct ErrorCard: View {
    let service: String
    /// The HTTP status the service answered with; nil when it did not answer at all.
    let status: Int?
    let message: String
    let retry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(status.map { "\(service) answered \($0)" } ?? "\(service) did not answer", systemImage: "exclamationmark.triangle")
                .font(.headline)
                .foregroundStyle(.danger)
            Text(message).font(.subheadline).foregroundStyle(.inkMuted)
            Button("Try again", action: retry)
                .buttonStyle(.borderedProminent)
                .tint(.sageDeep)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                .padding(.top, 4)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular, in: .rect(cornerRadius: 24, style: .continuous))
        .accessibilityElement(children: .contain)
    }
}
