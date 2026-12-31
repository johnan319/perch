import XCTest
import SwiftUI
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

final class DocumentStoreTests: XCTestCase {
    private func temporaryDocument(_ text: String) throws -> (URL, DocumentStore) {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("perch-tests-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("Today.md")
        try text.write(to: url, atomically: true, encoding: .utf8)
        return (url, DocumentStore(documentURL: url))
    }

    func testToggleChangesOnlyTheCheckboxRange() throws {
        let original = "# Wednesday\n\n- [ ] one\n- [x] two\n"
        let (url, store) = try temporaryDocument(original)
        let target = store.tasks[0]
        store.toggle(id: target.id)
        let after = try String(contentsOf: url, encoding: .utf8)
        XCTAssertEqual(after, "# Wednesday\n\n- [x] one\n- [x] two\n")
        XCTAssertTrue(store.tasks[0].isDone)
    }

    func testAddTaskAppendsChecklistLine() throws {
        let (url, store) = try temporaryDocument("# Today\n\n- [ ] one\n")
        store.addTask(text: "new thing\nwith newline")
        let after = try String(contentsOf: url, encoding: .utf8)
        XCTAssertTrue(after.hasSuffix("- [ ] new thing with newline\n"))
        XCTAssertEqual(store.tasks.last?.text, "new thing with newline")
    }

    func testUpdateTextKeepsNowMarker() throws {
        let (url, store) = try temporaryDocument("# Today\n\n- [ ] old !now\n")
        let target = store.tasks[0]
        store.updateText(id: target.id, text: "new")
        let after = try String(contentsOf: url, encoding: .utf8)
        XCTAssertEqual(after, "# Today\n\n- [ ] new !now\n")
    }

    func testDeleteRemovesOnlyThatTaskLine() throws {
        let original = "# Today\n\n- [ ] one\n- [ ] two\nnote\n"
        let (url, store) = try temporaryDocument(original)
        store.deleteTask(id: store.tasks[0].id)
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), "# Today\n\n- [ ] two\nnote\n")
        XCTAssertEqual(store.tasks.map(\.text), ["two"])
        XCTAssertEqual(store.undoActionName, "Delete Task")
        XCTAssertTrue(store.undo())
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), original)
    }

    func testUndoRedoWalksThroughEdits() throws {
        let original = "# Today\n\n- [ ] one\n- [x] two\n"
        let (url, store) = try temporaryDocument(original)
        store.toggle(id: store.tasks[0].id)
        let afterToggle = try String(contentsOf: url, encoding: .utf8)
        store.addTask(text: "three")
        let afterAdd = try String(contentsOf: url, encoding: .utf8)

        XCTAssertTrue(store.canUndo)
        XCTAssertTrue(store.undo())
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), afterToggle)
        XCTAssertTrue(store.canRedo)
        XCTAssertEqual(store.undoActionName, "Toggle Task")

        XCTAssertTrue(store.undo())
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), original)
        XCTAssertFalse(store.canUndo)

        XCTAssertTrue(store.redo())
        XCTAssertTrue(store.redo())
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), afterAdd)
        XCTAssertFalse(store.canRedo)
    }

    func testUndoIsRefusedAfterExternalChange() throws {
        let (url, store) = try temporaryDocument("# Today\n\n- [ ] one\n- [x] two\n")
        store.toggle(id: store.tasks[0].id)
        let external = "# Today\n\n- [ ] one\n- [x] two\n\n- [ ] from editor\n"
        try external.write(to: url, atomically: true, encoding: .utf8)

        XCTAssertFalse(store.undo())
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), external)
        XCTAssertFalse(store.canUndo)
        XCTAssertNotNil(store.conflictNotice)
        XCTAssertEqual(store.tasks.last?.text, "from editor")
    }

    func testMutationReloadsInsteadOfClobberingExternalEdit() throws {
        let (url, store) = try temporaryDocument("# Today\n\n- [ ] one\n")
        let external = "# Today\n\n- [ ] one\n- [ ] from editor\n"
        try external.write(to: url, atomically: true, encoding: .utf8)

        store.toggle(id: store.tasks[0].id)
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), external)
        XCTAssertNotNil(store.conflictNotice)
        XCTAssertEqual(store.tasks.map(\.text), ["one", "from editor"])

        // After seeing the reloaded content, the retried edit is applied and is undoable.
        store.toggle(id: store.tasks[0].id)
        XCTAssertTrue(store.tasks[0].isDone)
        XCTAssertTrue(store.canUndo)
    }

    func testNoHistoryUndoDoesNotClaimAConflict() throws {
        let (_, store) = try temporaryDocument("# Today\n\n- [ ] one\n")
        XCTAssertFalse(store.undo())
        XCTAssertNil(store.conflictNotice)
    }

    func testIslandShapeSpansItsRect() {
        let shape = IslandShape(topRadius: 24, bottomRadius: 34)
        let rect = CGRect(x: 0, y: 0, width: 660, height: 428)
        let bounds = shape.path(in: rect).boundingRect
        XCTAssertEqual(bounds.width, 660, accuracy: 0.5)
        XCTAssertEqual(bounds.height, 428, accuracy: 0.5)
    }
}

final class NowPlayingTests: XCTestCase {
    func testParsesAdapterJSON() throws {
        let json = """
        {"title":"Green Light","artist":"Lorde","album":"Melodrama","duration":234,
         "elapsedTime":54,"elapsedTimeNow":60,"playbackRate":1,"playing":true,
         "bundleIdentifier":"com.spotify.client","uniqueIdentifier":"abc"}
        """
        let np = try XCTUnwrap(NowPlayingSource.parse(json.data(using: .utf8)!))
        XCTAssertEqual(np.title, "Green Light")
        XCTAssertEqual(np.artist, "Lorde")
        XCTAssertEqual(np.duration, 234)
        XCTAssertEqual(np.elapsedAtFetch, 60)
        XCTAssertTrue(np.isPlaying)
        XCTAssertEqual(np.sourceName, "Spotify")
    }

    func testNullNowPlayingIsNil() {
        XCTAssertNil(NowPlayingSource.parse(Data("null\n".utf8)))
        XCTAssertNil(NowPlayingSource.parse(Data()))
    }

    func testElapsedAdvancesAtPlaybackRate() {
        let np = NowPlaying(title: "Song", artist: "", album: "", duration: 300,
                            elapsedAtFetch: 50, playbackRate: 1, isPlaying: true,
                            artworkData: nil, bundleIdentifier: "", fetchedAt: Date())
        XCTAssertEqual(np.elapsed(at: np.fetchedAt.addingTimeInterval(10)), 60, accuracy: 0.01)
    }

    func testPreservesArtworkAcrossPollsForSameTrack() {
        let art = Data([1, 2, 3, 4])
        let previous = NowPlaying(title: "Song", artist: "Artist", album: "Album", duration: 200,
                                  elapsedAtFetch: 10, playbackRate: 1, isPlaying: true,
                                  artworkData: art, bundleIdentifier: "com.spotify.client", fetchedAt: Date())
        var next = previous
        next.artworkData = nil
        let merged = NowPlayingSource.preservingArtwork(for: next, previous: previous)
        XCTAssertEqual(merged.artworkData, art)

        next.title = "Another Song"
        let changed = NowPlayingSource.preservingArtwork(for: next, previous: previous)
        XCTAssertNil(changed.artworkData)
    }

    func testParsesUnavailableTransportCommands() throws {
        let json = """
        {"title":"Assignment","duration":90.95,"elapsedTimeNow":1.2,"playbackRate":1,"playing":true,
         "bundleIdentifier":"com.apple.Music","supportedCommands":[
           {"id":4,"name":"NextTrack","enabled":false},
           {"id":5,"name":"PreviousTrack","enabled":true}
         ]}
        """
        let np = try XCTUnwrap(NowPlayingSource.parse(Data(json.utf8)))
        XCTAssertFalse(np.canNext)
        XCTAssertTrue(np.canPrevious)
        XCTAssertEqual(np.sourceName, "Music")
    }
}

final class UpdateControllerTests: XCTestCase {
    func testParsesGitHubReleaseAssets() throws {
        let sha = String(repeating: "a", count: 64)
        let json = """
        {
          "tag_name": "v0.0.4",
          "body": "Notes",
          "html_url": "https://github.com/johnan319/perch/releases/tag/v0.0.4",
          "draft": false,
          "prerelease": false,
          "assets": [
            {"name":"Perch-0.0.4.dmg","browser_download_url":"https://example.com/Perch-0.0.4.dmg","size":1234,"digest":"sha256:\(sha)"},
            {"name":"Perch-0.0.4.dmg.sha256","browser_download_url":"https://example.com/Perch-0.0.4.dmg.sha256","size":82}
          ]
        }
        """
        let release = try XCTUnwrap(UpdateController.parseRelease(Data(json.utf8)))
        XCTAssertEqual(release.version, "0.0.4")
        XCTAssertEqual(release.tagName, "v0.0.4")
        XCTAssertEqual(release.dmgURL.absoluteString, "https://example.com/Perch-0.0.4.dmg")
        XCTAssertEqual(release.checksumURL?.absoluteString, "https://example.com/Perch-0.0.4.dmg.sha256")
        XCTAssertEqual(release.expectedSHA256, sha)
        XCTAssertEqual(release.size, 1234)
    }

    func testComparesVersionsNumerically() {
        XCTAssertEqual(UpdateController.compareVersions("0.0.4", "0.0.3"), .orderedDescending)
        XCTAssertEqual(UpdateController.compareVersions("0.0.10", "0.0.9"), .orderedDescending)
        XCTAssertEqual(UpdateController.compareVersions("v0.0.4", "0.0.4"), .orderedSame)
        XCTAssertEqual(UpdateController.compareVersions("1.0", "1.0.0"), .orderedSame)
        XCTAssertEqual(UpdateController.compareVersions("0.0.2", "0.0.3"), .orderedAscending)
    }

    func testParsesChecksumFile() {
        let sha = String(repeating: "b", count: 64)
        let data = Data("\(sha)  Perch-0.0.4.dmg\n".utf8)
        XCTAssertEqual(UpdateController.parseChecksum(data), sha)
        XCTAssertNil(UpdateController.parseChecksum(Data("not a hash".utf8)))
    }
}

final class FocusTimerTests: XCTestCase {
    func testFocusLengthLabels() {
        XCTAssertEqual(FocusTimer.focusLengthLabel(minutes: 25), "25:00")
        XCTAssertEqual(FocusTimer.focusLengthLabel(minutes: 90), "1:30:00")
        XCTAssertEqual(FocusTimer.focusLengthLabel(minutes: 180), "3:00:00")
    }
}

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
