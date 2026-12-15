import XCTest
import SwiftUI
@testable import LiveDoc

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
            .appendingPathComponent("livedoc-tests-" + UUID().uuidString)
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
}
