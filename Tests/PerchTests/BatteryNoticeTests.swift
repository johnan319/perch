import XCTest
@testable import Perch

final class BatteryNoticeTests: XCTestCase {
    func testChargingNoticeFormatsTimeToFull() {
        let notice = BatteryNotice(snapshot: BatterySnapshot(level: 34, isPluggedIn: true, isCharging: true,
                                                             timeToEmpty: nil, timeToFull: 95))
        XCTAssertEqual(notice.title, "Charging")
        XCTAssertEqual(notice.subtitle, "34% · 1 hr 35 min to full")
        XCTAssertEqual(notice.symbolName, "battery.100.bolt")
    }

    func testUnpluggedNoticeFormatsRemainingTime() {
        let notice = BatteryNotice(snapshot: BatterySnapshot(level: 34, isPluggedIn: false, isCharging: false,
                                                             timeToEmpty: 69, timeToFull: nil))
        XCTAssertEqual(notice.title, "On battery")
        XCTAssertEqual(notice.subtitle, "34% · 1 hr 9 min remaining")
        XCTAssertEqual(notice.symbolName, "battery.50")
    }

    func testPluggedButNotChargingIsStillClear() {
        let notice = BatteryNotice(snapshot: BatterySnapshot(level: 80, isPluggedIn: true, isCharging: false,
                                                             timeToEmpty: 120, timeToFull: nil))
        XCTAssertEqual(notice.title, "Power connected")
        XCTAssertEqual(notice.subtitle, "80% · plugged in")
        XCTAssertEqual(notice.symbolName, "battery.100")
    }
}
