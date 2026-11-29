import SwiftUI

/// A dashed strip over content that is the last answer kept: what is shown is
/// what dadi last reported, and when, so old data never reads as current.
struct StaleBanner: View {
    /// When the shown data last arrived.
    let since: Date

    var body: some View {
        HStack(spacing: Spacing.x2) {
            Image(systemName: "clock.arrow.circlepath").font(.footnote.weight(.semibold))
            TimelineView(.periodic(from: since, by: 30)) { context in
                Text("Showing what dadi last reported \(since, format: .relative(presentation: .named, unitsStyle: .wide)).")
                    .id(context.date)
            }
            .font(.footnote)
            Spacer(minLength: 0)
        }
        .foregroundStyle(.inkMuted)
        .padding(.horizontal, Spacing.x3)
        .padding(.vertical, Spacing.x2)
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
        HStack(alignment: .top, spacing: Spacing.x2) {
            Image(systemName: "exclamationmark.triangle").font(.footnote.weight(.semibold)).padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(module) is down").font(.subheadline.weight(.semibold))
                Text("\(module) did not answer: \(why.hasSuffix(".") ? why : why + ".") The last read is shown.").font(.footnote)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.danger)
        .padding(.horizontal, Spacing.x3)
        .padding(.vertical, Spacing.x3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.danger.opacity(0.08), in: .rect(cornerRadius: Radius.card, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}
