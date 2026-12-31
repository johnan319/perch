import XCTest
@testable import Perch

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

}
