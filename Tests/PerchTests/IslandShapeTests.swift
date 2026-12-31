import XCTest
import SwiftUI
@testable import Perch

final class IslandShapeTests: XCTestCase {
    func testIslandShapeSpansItsRect() {
        let shape = IslandShape(topRadius: 24, bottomRadius: 34)
        let rect = CGRect(x: 0, y: 0, width: 660, height: 428)
        let bounds = shape.path(in: rect).boundingRect
        XCTAssertEqual(bounds.width, 660, accuracy: 0.5)
        XCTAssertEqual(bounds.height, 428, accuracy: 0.5)
    }
}
