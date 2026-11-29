import SwiftUI
import Testing
@testable import Khisso

@Suite struct TitleFitTests {
    @Test func aWordThatFitsAtTheDefaultSizeBreaksTheLineAtALargeOne() {
        let title = "Organizational planning"
        #expect(TitleFit.lines(title, width: 130, weight: .semibold, size: .large, maxLines: 3) == 3)
        #expect(TitleFit.lines(title, width: 130, weight: .semibold, size: .accessibility3, maxLines: 3) == 1)
    }

    @Test func lineHeightGrowsWithTheTypeSize() {
        #expect(TitleFit.lineScale(size: .large) == 1)
        #expect(TitleFit.lineScale(size: .accessibility3) > 1.5)
        #expect(TitleFit.lineScale(size: .xSmall) < 1)
    }
}
