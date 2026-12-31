import XCTest
@testable import Perch

final class ParserTests: XCTestCase {
    func testParsesHeadingTasksAndNowMarker() {
        let text = "# Wednesday\n\n- [ ] Ship the plan !now\n- [x] Standup\n- hello\n"
        let parsed = DocumentStore.parse(text)
        XCTAssertEqual(parsed.title, "Wednesday")
        XCTAssertEqual(parsed.tasks.count, 2)
        XCTAssertEqual(parsed.tasks[0].text, "Ship the plan")
        XCTAssertTrue(parsed.tasks[0].isNow)
        XCTAssertFalse(parsed.tasks[0].isDone)
        XCTAssertTrue(parsed.tasks[1].isDone)
    }

    func testHandlesCRLFAndMixedBullets() {
        let text = "# Today\r\n\r\n* [ ] one\r\n+ [x] two\r\n1. [ ] three\r\n"
        let parsed = DocumentStore.parse(text)
        XCTAssertEqual(parsed.tasks.map { $0.text }, ["one", "two", "three"])
        XCTAssertEqual(parsed.tasks.map { $0.isDone }, [false, true, false])
    }

    func testIgnoresNonChecklistBullets() {
        let parsed = DocumentStore.parse("- plain\n* [ ]\nnot a task")
        XCTAssertTrue(parsed.tasks.isEmpty)
    }

    func testEmptyDocumentFallsBackToToday() {
        let parsed = DocumentStore.parse("")
        XCTAssertEqual(parsed.title, "Today")
        XCTAssertTrue(parsed.tasks.isEmpty)
    }
}
