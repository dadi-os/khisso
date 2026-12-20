import SwiftUI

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
            .transition(.reveal)
    }
}
