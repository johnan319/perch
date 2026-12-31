import XCTest
@testable import Perch

final class FocusTimerTests: XCTestCase {
    func testFocusLengthLabels() {
        XCTAssertEqual(FocusTimer.focusLengthLabel(minutes: 25), "25:00")
        XCTAssertEqual(FocusTimer.focusLengthLabel(minutes: 90), "1:30:00")
        XCTAssertEqual(FocusTimer.focusLengthLabel(minutes: 180), "3:00:00")
    }
}
