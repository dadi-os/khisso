import SwiftUI

/// The ways to look at the Planner's timeline in portrait, chosen from the title menu. Week is not one of them: it is
/// a landscape view, chosen from the landscape bar's segmented control (`PlannerRoute.week`).
enum PlannerMode: String, CaseIterable, Hashable {
    case day = "Day"
    case month = "Month"

    /// The symbol of the Someday button.
    static let somedaySymbol = "tray"

    var symbol: String {
        switch self {
        case .day: "clock"
        case .month: "calendar"
        }
    }
}

/// What the Planner page shows: its plans or its tasks, one at a time; the title menu switches between them.
enum PlannerSection: String, CaseIterable, Hashable {
    case timeline = "Timeline"
    case checklist = "Checklist"

    var symbol: String {
        switch self {
        case .timeline: "calendar"
        case .checklist: "checklist"
        }
    }
}

/// Where the Planner is: the section, the timeline's view, and the day Day was opened on from Week or Month. The one
/// state the title menu, Go to date, Today, Week and Month and a re-tap of the Planner tab all change.
struct PlannerRoute: Equatable {
    var section = PlannerSection.timeline
    var mode = PlannerMode.day
    /// The day Day shows when it was opened from another view; nil for today.
    var day: Date?
    /// True while landscape shows the Week; portrait has no Week and shows Day.
    var week = false

    /// Shows the timeline in `mode`, on today.
    mutating func show(_ mode: PlannerMode) {
        section = .timeline
        self.mode = mode
        week = false
        day = nil
    }

    /// Shows the Week (landscape).
    mutating func showWeek() {
        section = .timeline
        week = true
        day = nil
    }

    /// Shows the Checklist.
    mutating func showChecklist() {
        section = .checklist
    }

    /// Shows `day` in the Day view.
    mutating func open(day: Date, calendar: Calendar = .current) {
        section = .timeline
        mode = .day
        week = false
        self.day = calendar.startOfDay(for: day)
    }

    /// True when the Planner is on its root: Day on today.
    func isRoot(calendar: Calendar = .current, now: Date = .now) -> Bool {
        section == .timeline && mode == .day && !week && (day.map { calendar.isDate($0, inSameDayAs: now) } ?? true)
    }

    /// A tap on the already selected Planner tab: anywhere but the root it returns to Timeline, Day, today and answers
    /// false; at the root it changes nothing and answers true, so the page scrolls to now.
    mutating func reselect(calendar: Calendar = .current, now: Date = .now) -> Bool {
        if isRoot(calendar: calendar, now: now) { return true }
        show(.day)
        return false
    }
}

/// The period a timeline view shows (a month, a week's range, a day), which the navigation bar prints as its title.
struct PlannerLabelKey: PreferenceKey {
    static let defaultValue = ""

    /// Keeps the latest title a page reports.
    static func reduce(value: inout String, nextValue: () -> String) {
        let next = nextValue()
        if !next.isEmpty { value = next }
    }
}

/// The Planner: its plans (Day and Month, and in landscape the Week with its own Day and Month) or its tasks (the Checklist), one at a time. Plans and tasks are
/// read-only here: Ankur ticks a task, says whether he attended a plan, and messages the agent that keeps either. A
/// task swipes right to tick and left to message its agent; a plan or task taps open its sheet and a plan long-presses
/// for a menu.
struct PlannerPage: View {
    @Binding var route: PlannerRoute
    /// False while dadi is out of reach: every view shows the last answer.
    let online: Bool

    @State private var actions: PlannerActions
    /// The period the timeline shows, the bar's title.
    @State private var label = ""
    /// Bumped to scroll the Day view to now.
    @State private var scrollNow = 0
    /// True while Go to date is up.
    @State private var goingTo = false
    /// How many things wait in Someday, on its bar button.
    @State private var somedayCount: Int?
    @Environment(PlannerStore.self) private var planner
    @Environment(\.landscape) private var landscape

    /// - Parameters:
    ///   - message: opens the thread of the agent with this id, with the text ready in its composer when given.
    ///   - reachable: whether an agent can still be messaged.
    ///   - nameOf: an agent's name for display.
    init(store: PlannerStore, route: Binding<PlannerRoute>, online: Bool, message: @escaping (String, String?) -> Void, reachable: @escaping (String) -> Bool, nameOf: @escaping (String) -> String) {
        _route = route
        self.online = online
        _actions = State(initialValue: PlannerActions(store: store, message: message, reachable: reachable, nameOf: nameOf))
    }

    var body: some View {
        Group {
            switch route.section {
            case .checklist:
                ChecklistView(actions: actions, online: online)
                    .transition(.opacity)
            case .timeline where landscape:
                PlannerLandscape(actions: actions, online: online, route: route, scrollNow: scrollNow, openDay: show(_:))
                    .transition(.opacity)
            case .timeline:
                switch route.mode {
                case .day:
                    DayView(actions: actions, online: online, day: route.day ?? .now, scrollNow: scrollNow)
                        .id(route.day)
                        .transition(.opacity)
                case .month:
                    MonthView(actions: actions, online: online, openDay: show(_:))
                        .transition(.opacity)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .bottom) {
            MarkBanner(actions: actions)
                .animation(Motion.settle, value: actions.ticker.undo)
                .animation(Motion.settle, value: actions.ticker.failure)
                .animation(Motion.settle, value: actions.attendedFailure)
        }
        .onPreferenceChange(PlannerLabelKey.self) { label = $0 }
        .plannerSheets(actions: actions, online: online)
        .sheet(isPresented: $goingTo) {
            PlannerGoTo(actions: actions, route: route, online: online) { next in
                goingTo = false
                withAnimation(Motion.settle) { route = next }
            }
            .presentationDetents([.medium, .large])
        }
        .onAppear {
            actions.openDay = { day in
                actions.sheet = nil
                show(day)
            }
        }
        .sensoryFeedback(.pick, trigger: route)
        .task(id: planner.changes) { somedayCount = try? await SomedayCount.of(planner) }
        .navigationTitle(route.section == .checklist ? "Checklist" : label)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarTitleMenu { titleMenu }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Today") {
                    withAnimation(Motion.settle) { route.show(route.section == .timeline && !route.week ? route.mode : .day) }
                    scrollNow += 1
                }
                .disabled(route.section == .checklist)
            }
            if landscape, route.section == .timeline {
                ToolbarItem(placement: .principal) { PlannerViewPicker(route: $route) }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { goingTo = true } label: { Label("Go to date", systemImage: "calendar") }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button { actions.sheet = .someday } label: { Label("Someday", systemImage: PlannerMode.somedaySymbol) }
                    .badge(somedayCount ?? 0)
                    .accessibilityLabel("Someday\(somedayCount.map { ", \($0)" } ?? "")")
            }
        }
    }

    /// The title's menu: Timeline or Checklist, and in portrait the timeline's Day or Month.
    @ViewBuilder
    private var titleMenu: some View {
        Picker("Page", selection: Binding(get: { route.section }, set: { next in withAnimation(Motion.settle) { route = PlannerGoTo.picking(next, from: route) } })) {
            ForEach(PlannerSection.allCases, id: \.self) { section in
                Label(section.rawValue, systemImage: section.symbol).tag(section)
            }
        }
        if route.section == .timeline, !landscape {
            Picker("View", selection: Binding(get: { route.mode }, set: { mode in withAnimation(Motion.settle) { route.show(mode) } })) {
                ForEach(PlannerMode.allCases, id: \.self) { mode in
                    Label(mode.rawValue, systemImage: mode.symbol).tag(mode)
                }
            }
        }
    }

    /// Shows `day` in the Day view.
    private func show(_ day: Date) {
        withAnimation(Motion.settle) { route.open(day: day) }
    }
}
