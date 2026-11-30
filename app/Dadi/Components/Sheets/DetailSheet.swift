import SwiftUI

/// The 4 pt-scale spacing the sheets that are not lists share.
enum SheetLayout {
    /// Space between blocks.
    static let gap = Spacing.x4
    /// Space between rows of a block.
    static let inner = Spacing.x3
    /// Space from the sheet's edges to its content.
    static let inset = Spacing.x6
}

/// The one anatomy of a detail sheet, as Apple's detail sheets are built (Calendar's event, Contacts' card, Home's
/// accessory settings): a navigation bar with the title and Done, then an inset grouped list. Its sections are the situation
/// line with an optional accessory (a switch) and `controls`, the facts as label and value rows, the actions as rows, a
/// problem line, then `sections` (each an `InsetCard`, which is a list section) and, for a card that shows something live,
/// a `screen` that runs the section's full width. A sheet presents it with the system detents and grabber.
struct DetailSheet<Situation: View, Accessory: View, Controls: View, Facts: View, Rail: View, Sections: View, Screen: View>: View {
    let title: String
    var hasFacts = true
    var hasRail = true
    var hasSections = true
    /// A failed action or read, shown under the actions.
    var problem: String?
    @ViewBuilder let situation: () -> Situation
    @ViewBuilder let accessory: () -> Accessory
    @ViewBuilder let controls: () -> Controls
    @ViewBuilder let facts: () -> Facts
    @ViewBuilder let rail: () -> Rail
    @ViewBuilder let sections: () -> Sections
    @ViewBuilder let screen: () -> Screen
    /// Whether the bar offers Done; a sheet without it (and without a title) has no bar and is dismissed by its grabber,
    /// a swipe down or the VoiceOver escape.
    private var done = true

    @Environment(\.dismiss) private var dismiss
    /// Docked in a landscape pane there is nothing to dismiss, so there is no Done.
    @Environment(\.isPresented) private var presented

    init(title: String, hasFacts: Bool = true, hasRail: Bool = true, hasSections: Bool = true, problem: String? = nil, @ViewBuilder situation: @escaping () -> Situation, @ViewBuilder accessory: @escaping () -> Accessory, @ViewBuilder controls: @escaping () -> Controls, @ViewBuilder facts: @escaping () -> Facts, @ViewBuilder rail: @escaping () -> Rail, @ViewBuilder sections: @escaping () -> Sections, @ViewBuilder screen: @escaping () -> Screen) {
        self.title = title
        self.hasFacts = hasFacts
        self.hasRail = hasRail
        self.hasSections = hasSections
        self.problem = problem
        self.situation = situation
        self.accessory = accessory
        self.controls = controls
        self.facts = facts
        self.rail = rail
        self.sections = sections
        self.screen = screen
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(alignment: .center, spacing: SheetLayout.inner) {
                        situation()
                            .frame(maxWidth: .infinity, alignment: .leading)
                        accessory()
                    }
                    controls()
                }
                if hasFacts { Section { facts() } }
                if hasRail { Section { rail() } }
                if let problem {
                    Section { ProblemLabel(problem) }
                }
                if hasSections { sections() }
                Section {
                    screen()
                        .listRowInsets(EdgeInsets())
                }
            }
            .listStyle(.insetGrouped)
            .listSectionSpacing(.compact)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if presented && done {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                    }
                }
            }
            .toolbar(done || !title.isEmpty ? .automatic : .hidden, for: .navigationBar)
            .contentMargins(.top, done || !title.isEmpty ? 0 : SheetLayout.inset, for: .scrollContent)
            .modifier(PopoverGround(on: !done))
        }
    }

    /// This sheet as a popover: no Done and, untitled, no bar (its content starts under the grabber with the sheet's inset),
    /// on the app's own field rather than the grouped list's bright grey and white, so opening it does not brighten the screen.
    func popover() -> Self {
        var sheet = self
        sheet.done = false
        return sheet
    }
}

extension DetailSheet where Accessory == EmptyView, Controls == EmptyView {
    /// A sheet with a live screen and no accessory or controls.
    init(title: String, hasFacts: Bool = true, hasRail: Bool = true, hasSections: Bool = true, problem: String? = nil, @ViewBuilder situation: @escaping () -> Situation, @ViewBuilder facts: @escaping () -> Facts, @ViewBuilder rail: @escaping () -> Rail, @ViewBuilder sections: @escaping () -> Sections, @ViewBuilder screen: @escaping () -> Screen) {
        self.init(title: title, hasFacts: hasFacts, hasRail: hasRail, hasSections: hasSections, problem: problem, situation: situation, accessory: { EmptyView() }, controls: { EmptyView() }, facts: facts, rail: rail, sections: sections, screen: screen)
    }
}

extension DetailSheet where Accessory == EmptyView, Controls == EmptyView, Screen == EmptyView {
    /// A sheet with no accessory, controls or live screen.
    init(title: String, hasFacts: Bool = true, hasRail: Bool = true, hasSections: Bool = true, problem: String? = nil, @ViewBuilder situation: @escaping () -> Situation, @ViewBuilder facts: @escaping () -> Facts, @ViewBuilder rail: @escaping () -> Rail, @ViewBuilder sections: @escaping () -> Sections) {
        self.init(title: title, hasFacts: hasFacts, hasRail: hasRail, hasSections: hasSections, problem: problem, situation: situation, facts: facts, rail: rail, sections: sections) { EmptyView() }
    }
}

extension DetailSheet where Screen == EmptyView {
    /// A sheet with an accessory and controls and no live screen.
    init(title: String, hasFacts: Bool = true, hasRail: Bool = true, hasSections: Bool = true, problem: String? = nil, @ViewBuilder situation: @escaping () -> Situation, @ViewBuilder accessory: @escaping () -> Accessory, @ViewBuilder controls: @escaping () -> Controls, @ViewBuilder facts: @escaping () -> Facts, @ViewBuilder rail: @escaping () -> Rail, @ViewBuilder sections: @escaping () -> Sections) {
        self.init(title: title, hasFacts: hasFacts, hasRail: hasRail, hasSections: hasSections, problem: problem, situation: situation, accessory: accessory, controls: controls, facts: facts, rail: rail, sections: sections) { EmptyView() }
    }
}

/// The field behind a popover's list in place of the grouped background.
private struct PopoverGround: ViewModifier {
    let on: Bool

    func body(content: Content) -> some View {
        if on { content.fieldGround() } else { content }
    }
}
