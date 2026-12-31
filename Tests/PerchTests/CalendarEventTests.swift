import XCTest
@testable import Perch

final class CalendarEventTests: XCTestCase {
    private func event(id: String, startOffset: TimeInterval, duration: TimeInterval, now: Date) -> CalendarEvent {
        CalendarEvent(id: id, title: id, start: now.addingTimeInterval(startOffset),
                      end: now.addingTimeInterval(startOffset + duration), isAllDay: false,
                      location: nil, calendarName: "Work", url: nil)
    }

    func testCountdownTextCoversRangesAndNow() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        let e = event(id: "e", startOffset: 25 * 60, duration: 30 * 60, now: now)
        XCTAssertEqual(e.countdownText(at: now), "in 25 min")
        XCTAssertEqual(e.countdownText(at: e.start.addingTimeInterval(-90 * 60)), "in 1 hr 30 min")
        XCTAssertEqual(e.countdownText(at: e.start.addingTimeInterval(-60 * 60)), "in 1 hr")
        XCTAssertTrue(e.isHappening(at: e.start.addingTimeInterval(5)))
        XCTAssertEqual(e.countdownText(at: e.start.addingTimeInterval(5)), "Now")
    }

    func testPickNextSkipsFinishedAndKeepsSoonest() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        let done = event(id: "done", startOffset: -1200, duration: 600, now: now)
        let later = event(id: "later", startOffset: 7200, duration: 600, now: now)
        let soon = event(id: "soon", startOffset: 600, duration: 600, now: now)
        let picked = CalendarModel.pickNext(from: [later, done, soon], now: now)
        XCTAssertEqual(picked?.id, "soon")
        XCTAssertNil(CalendarModel.pickNext(from: [done], now: now))
    }

    func testAllDayRangeAndChipText() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        let allDay = CalendarEvent(id: "a", title: "Holiday", start: now, end: now.addingTimeInterval(86400),
                                   isAllDay: true, location: nil, calendarName: "Home", url: nil)
        XCTAssertEqual(allDay.timeRangeText, "All day")
        XCTAssertTrue(allDay.isHappening(at: now.addingTimeInterval(5)))
        let soon = event(id: "s", startOffset: 10 * 60, duration: 600, now: now)
        XCTAssertTrue(soon.chipText(at: now).hasPrefix("Next · ") || soon.chipText(at: now).hasPrefix("Tomorrow · "))
    }
}
