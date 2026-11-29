import SwiftUI

/// A one-point rule in dadi's rule color: a horizontal line across its container, or a vertical one down it.
struct Hairline: View {
    var axis: Axis = .horizontal

    var body: some View {
        switch axis {
        case .horizontal: Rectangle().fill(Color.rule).frame(height: 1)
        case .vertical: Rectangle().fill(Color.rule).frame(width: 1)
        }
    }
}
