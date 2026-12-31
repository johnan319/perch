import XCTest
@testable import Perch

final class AppModelIntegrationTests: XCTestCase {
    private var dir: URL!
    private var defaultsName: String!
    private var defaults: UserDefaults!

    override func setUpWithError() throws {
        dir = try makeTestDirectory(prefix: "perch-appmodel")
        (defaultsName, defaults) = makeTestDefaults()
    }

    override func tearDownWithError() throws {
        XCTAssertNotNil(defaults)
        defaults.removePersistentDomain(forName: defaultsName)
        if let dir { try? FileManager.default.removeItem(at: dir) }
    }

    private func makeModel() throws -> (AppModel, URL) {
        let url = try makeTestDocument("# Today\n\n- [ ] one !now\n- [x] two\n", in: dir)
        let metrics = NotchMetrics(screenFrame: CGRect(x: 0, y: 0, width: 1800, height: 1169),
                                   notchWidth: 220, notchHeight: 38, hasNotch: true)
        let model = AppModel(metrics: metrics, documentURL: url, defaults: defaults)
        return (model, url)
    }

    func testStartFocusUsesConfiguredLengthAndCompactPresentation() throws {
        let (model, _) = try makeModel()
        defer { model.stopFocus() }
        model.timer.focusMinutes = 45
        model.startFocus()

        XCTAssertEqual(model.timer.phase, .running)
        XCTAssertEqual(model.timer.total, 45 * 60, accuracy: 0.01)
        XCTAssertEqual(model.timer.displayString, "45:00")
        waitUntil("compact presentation while focus is running") {
            model.basePresentation == .compact
        }

        model.stopFocus()
        waitUntil("timer stops back to dormant") {
            model.basePresentation == .dormant
        }
    }

    func testQuickCaptureExpandsAndAddsTaskToDisk() throws {
        let (model, url) = try makeModel()
        defer { model.cancelEditing() }

        model.quickCaptureNow()
        waitUntil("quick capture expands") { model.presentation == .expanded }
        waitUntil("quick capture focuses add field") { model.editingField == .add }

        model.newTaskText = "Write integration tests"
        model.commitEditing()

        XCTAssertEqual(model.document.tasks.last?.text, "Write integration tests")
        XCTAssertEqual(model.totalCount, 3)
        XCTAssertEqual(model.doneCount, 1)
        let disk = try String(contentsOf: url, encoding: .utf8)
        XCTAssertTrue(disk.contains("- [ ] Write integration tests"))
    }

    func testBatteryPreviewShowsTransientCard() throws {
        let (model, _) = try makeModel()
        defer { model.dismissTransient() }

        model.debugBatteryPreview(pluggedIn: true)
        XCTAssertEqual(model.transientText, "Charging")
        XCTAssertEqual(model.presentation, .expanded)
        if case .battery(let notice) = model.transientKind {
            XCTAssertTrue(notice.snapshot.isCharging)
            XCTAssertTrue(notice.subtitle.hasSuffix("42 min to full"))
            XCTAssertTrue(notice.subtitle.contains("%"))
        } else {
            XCTFail("Expected battery transient")
        }
    }
}
