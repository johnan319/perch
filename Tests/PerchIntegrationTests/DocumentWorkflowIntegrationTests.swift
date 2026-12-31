import XCTest
@testable import Perch

final class DocumentWorkflowIntegrationTests: XCTestCase {
    private var dir: URL!

    override func setUpWithError() throws {
        dir = try makeTestDirectory(prefix: "perch-doc-flow")
    }

    override func tearDownWithError() throws {
        if let dir { try? FileManager.default.removeItem(at: dir) }
    }

    func testWorkflowPersistsAcrossStoreInstances() throws {
        let url = try makeTestDocument("# Today\n\n- [ ] one\n", in: dir)
        let store = DocumentStore(documentURL: url)

        store.addTask(text: "two")
        store.toggle(id: store.tasks[0].id)
        store.updateText(id: store.tasks[1].id, text: "two updated")
        store.deleteTask(id: store.tasks[1].id)

        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8),
                       "# Today\n\n- [x] one\n")
        XCTAssertTrue(store.undo())
        XCTAssertEqual(store.tasks.map(\.text), ["one", "two updated"])
        XCTAssertEqual(store.tasks[0].isDone, true)

        // A fresh store sees the same on-disk state and can continue editing.
        let reopened = DocumentStore(documentURL: url)
        XCTAssertEqual(reopened.title, "Today")
        XCTAssertEqual(reopened.tasks.map(\.text), ["one", "two updated"])
        XCTAssertTrue(reopened.tasks[0].isDone)
        reopened.toggle(id: reopened.tasks[1].id)
        XCTAssertTrue(try String(contentsOf: url, encoding: .utf8).contains("- [x] two updated"))
    }

    func testExternalFileEditReloadsThroughDirectoryWatcher() throws {
        let url = try makeTestDocument("# Today\n\n- [ ] one\n", in: dir)
        let store = DocumentStore(documentURL: url)
        XCTAssertEqual(store.tasks.map(\.text), ["one"])

        let external = "# Today\n\n- [ ] one\n- [ ] from editor\n"
        try external.write(to: url, atomically: true, encoding: .utf8)
        waitUntil("document watcher reloads external edit") {
            store.tasks.map(\.text) == ["one", "from editor"]
        }
        XCTAssertEqual(store.documentText, external)
        XCTAssertFalse(store.canUndo)
    }

    func testStaleMutationReloadsAndRetrySucceeds() throws {
        let url = try makeTestDocument("# Today\n\n- [ ] one\n", in: dir)
        let store = DocumentStore(documentURL: url)

        let external = "# Today\n\n- [ ] one\n- [ ] from editor\n"
        try external.write(to: url, atomically: true, encoding: .utf8)

        // Mutate before the debounced watcher reload has run: the store must refuse the stale edit.
        store.toggle(id: store.tasks[0].id)
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), external)
        XCTAssertNotNil(store.conflictNotice)
        XCTAssertEqual(store.tasks.map(\.text), ["one", "from editor"])

        store.toggle(id: store.tasks[0].id)
        XCTAssertTrue(store.tasks[0].isDone)
        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8),
                       "# Today\n\n- [x] one\n- [ ] from editor\n")
        XCTAssertTrue(store.canUndo)
    }
}
