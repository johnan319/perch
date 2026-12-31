import XCTest
@testable import Perch

final class HotKeyChoiceTests: XCTestCase {
    func testPresetsAreDistinctAndAvailable() {
        XCTAssertEqual(Set(HotKeyChoice.allCases.map(\.rawValue)).count, HotKeyChoice.allCases.count)
        XCTAssertEqual(Set(HotKeyChoice.allCases.map(\.displayName)).count, HotKeyChoice.allCases.count)
        for choice in HotKeyChoice.allCases {
            XCTAssertNotEqual(choice.carbonModifiers, 0)
            XCTAssertEqual(choice.keyCode, 49)
        }
        XCTAssertEqual(HotKeyChoice.controlOptionSpace.displayName, "⌃⌥Space")
    }
}
