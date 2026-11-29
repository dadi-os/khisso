import SwiftUI

/// The 4 pt-scale spacing every sheet shares.
enum SheetLayout {
    /// Space between the header, the facts, the rail and the sections.
    static let gap: CGFloat = 16
    /// Space between inset cards.
    static let inner: CGFloat = 12
    /// Space from the sheet's edges to its content.
    static let inset: CGFloat = 24
}

/// The rule between a sheet's facts and its actions.
struct SheetRule: View {
    var body: some View {
        Divider().overlay(Color.rule)
    }
}

/// The one anatomy of a detail sheet, as Thaali's `DetailCard`: a header (title over one situation line), a block of
/// label/value fact rows, a single action rail under a rule, a problem line, then inset cards and, for a card that shows
/// something live, a `screen` that runs the sheet's full width. Every gap is one step of the 4 pt scale (`gap` between
/// blocks, `inner` inside the inset stack) and the content sits 24 pt from the sheet's edges, so rows start at the same
/// offsets from one sheet to the next. A sheet whose screen reaches the bottom sets `bottomInset` to 0.
struct DetailSheet<Situation: View, Facts: View, Rail: View, Sections: View, Screen: View>: View {
    let title: String
    var hasFacts = true
    var hasRail = true
    var hasSections = true
    /// A failed action or read, shown under the rail.
    var problem: String?
    var bottomInset = SheetLayout.inset
    @ViewBuilder let situation: () -> Situation
    @ViewBuilder let facts: () -> Facts
    @ViewBuilder let rail: () -> Rail
    @ViewBuilder let sections: () -> Sections
    @ViewBuilder let screen: () -> Screen

    init(title: String, hasFacts: Bool = true, hasRail: Bool = true, hasSections: Bool = true, problem: String? = nil, bottomInset: CGFloat = SheetLayout.inset, @ViewBuilder situation: @escaping () -> Situation, @ViewBuilder facts: @escaping () -> Facts, @ViewBuilder rail: @escaping () -> Rail, @ViewBuilder sections: @escaping () -> Sections, @ViewBuilder screen: @escaping () -> Screen) {
        self.title = title
        self.hasFacts = hasFacts
        self.hasRail = hasRail
        self.hasSections = hasSections
        self.problem = problem
        self.bottomInset = bottomInset
        self.situation = situation
        self.facts = facts
        self.rail = rail
        self.sections = sections
        self.screen = screen
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SheetLayout.gap) {
            SheetHeader(title: title, situation: situation)
                .padding(.horizontal, SheetLayout.inset)
            if hasFacts { VStack(spacing: 0, content: facts).padding(.horizontal, SheetLayout.inset) }
            if hasRail {
                SheetRule().padding(.horizontal, SheetLayout.inset)
                VStack(alignment: .leading, spacing: 8, content: rail).padding(.horizontal, SheetLayout.inset)
            }
            if let problem {
                ProblemLabel(problem)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, SheetLayout.inset)
            }
            if hasSections { VStack(alignment: .leading, spacing: SheetLayout.inner, content: sections).padding(.horizontal, SheetLayout.inset) }
            screen()
        }
        .padding(.top, SheetLayout.inset)
        .padding(.bottom, bottomInset)
    }
}

extension DetailSheet where Screen == EmptyView {
    /// A sheet with no live screen.
    init(title: String, hasFacts: Bool = true, hasRail: Bool = true, hasSections: Bool = true, problem: String? = nil, @ViewBuilder situation: @escaping () -> Situation, @ViewBuilder facts: @escaping () -> Facts, @ViewBuilder rail: @escaping () -> Rail, @ViewBuilder sections: @escaping () -> Sections) {
        self.init(title: title, hasFacts: hasFacts, hasRail: hasRail, hasSections: hasSections, problem: problem, situation: situation, facts: facts, rail: rail, sections: sections) { EmptyView() }
    }
}
