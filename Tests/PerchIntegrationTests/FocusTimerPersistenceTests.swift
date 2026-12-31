import XCTest
@testable import Perch

final class FocusTimerPersistenceTests: XCTestCase {
    private var defaultsName: String!
    private var defaults: UserDefaults!

    override func setUp() {
        (defaultsName, defaults) = makeTestDefaults()
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: defaultsName)
    }

    func testFocusLengthPersistsAndClampsAcrossInstances() {
        let timer = FocusTimer(defaults: defaults)
        XCTAssertEqual(timer.focusMinutes, 25)

        timer.focusMinutes = 45
        let reloaded = FocusTimer(defaults: defaults)
        XCTAssertEqual(reloaded.focusMinutes, 45)
        XCTAssertEqual(reloaded.focusLengthLabel, "45:00")

        reloaded.focusMinutes = 500
        XCTAssertEqual(reloaded.focusMinutes, 180)
        let clamped = FocusTimer(defaults: defaults)
        XCTAssertEqual(clamped.focusMinutes, 180)

        clamped.focusMinutes = 1
        XCTAssertEqual(clamped.focusMinutes, 5)
        XCTAssertEqual(FocusTimer(defaults: defaults).focusMinutes, 5)
    }

    func testRunningTimerSurvivesRelaunch() {
        let timer = FocusTimer(defaults: defaults)
        timer.start(seconds: 120, attachedTaskID: "1|Ship it", isBreak: false)
        XCTAssertEqual(timer.phase, .running)

        let restored = FocusTimer(defaults: defaults)
        XCTAssertEqual(restored.phase, .running)
        XCTAssertEqual(restored.total, 120, accuracy: 0.01)
        XCTAssertGreaterThan(restored.remaining, 110)
        XCTAssertEqual(restored.attachedTaskID, "1|Ship it")
        restored.stop()
        XCTAssertEqual(FocusTimer(defaults: defaults).phase, .idle)
    }

    func testPausedTimerSurvivesRelaunch() {
        let timer = FocusTimer(defaults: defaults)
        timer.start(seconds: 60)
        timer.pause()
        let remaining = timer.remaining
        let restored = FocusTimer(defaults: defaults)
        XCTAssertEqual(restored.phase, .paused)
        XCTAssertEqual(restored.remaining, remaining, accuracy: 0.01)
        restored.stop()
    }

    func testCompletedTimerFiresFinishOnce() {
        let timer = FocusTimer(defaults: defaults)
        let finished = expectation(description: "timer finishes")
        timer.onFinish = { finished.fulfill() }
        timer.start(seconds: 0.15)
        wait(for: [finished], timeout: 1.5)
        XCTAssertEqual(timer.phase, .idle)
        XCTAssertFalse(timer.lastFinishedWasBreak)
        XCTAssertEqual(timer.remaining, 0)
    }
}
