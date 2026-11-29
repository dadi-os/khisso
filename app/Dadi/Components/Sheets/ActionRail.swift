import SwiftUI

/// What one action of a sheet is.
enum RailItem: Identifiable {
    /// A yes/no pair that selects: "Attended | Didn't attend", where tapping the chosen one clears it.
    case choice(first: String, second: String, selection: Bool?, choose: (Bool?) -> Void)
    /// A plain action: "Message agent", "Mark done"; a `destructive` one ("Stop") reads in red.
    case action(title: String, symbol: String?, emphasis: Bool = false, destructive: Bool = false, run: () -> Void)

    var id: String {
        switch self {
        case .choice(let first, _, _, _): "choice:\(first)"
        case .action(let title, _, _, _, _): "action:\(title)"
        }
    }
}

/// A sheet's actions as list rows, as Calendar and Contacts list theirs: each plain action a tinted button row (the
/// emphasised one semibold), and a yes/no question as one row of two bordered buttons where the chosen one is filled and
/// tapping it again clears the answer.
struct ActionRail: View {
    let items: [RailItem]

    var body: some View {
        ForEach(items) { item in
            switch item {
            case .choice(let first, let second, let selection, let choose):
                HStack(spacing: Spacing.x2) {
                    answer(first, chosen: selection == true) { choose(selection == true ? nil : true) }
                    answer(second, chosen: selection == false) { choose(selection == false ? nil : false) }
                }
            case .action(let title, let symbol, let emphasis, let destructive, let run):
                Button(role: destructive ? .destructive : nil, action: run) {
                    if let symbol { Label(title, systemImage: symbol) } else { Text(title) }
                }
                .fontWeight(emphasis ? .semibold : .regular)
            }
        }
    }

    /// One answer of a yes/no pair: filled while chosen.
    @ViewBuilder
    private func answer(_ title: String, chosen: Bool, choose: @escaping () -> Void) -> some View {
        let button = Button(action: choose) { Text(title).frame(maxWidth: .infinity) }
        if chosen {
            button.buttonStyle(.borderedProminent).accessibilityAddTraits(.isSelected)
        } else {
            button.buttonStyle(.bordered)
        }
    }
}
