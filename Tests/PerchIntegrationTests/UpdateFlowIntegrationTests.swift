import XCTest
@testable import Perch

final class UpdateFlowIntegrationTests: XCTestCase {
    private var session: URLSession!
    private let feedURL = URL(string: "https://updates.test/releases/latest")!

    override func setUp() {
        MockURLProtocol.reset()
        session = makeMockSession()
    }

    override func tearDown() {
        session.invalidateAndCancel()
        MockURLProtocol.reset()
    }

    private func releaseJSON(version: String, checksum: String? = nil, includeDigest: Bool = true) -> Data {
        let sha = checksum ?? String(repeating: "a", count: 64)
        let digestField = includeDigest ? ",\"digest\":\"sha256:\(sha)\"" : ""
        let json = """
        {
          "tag_name": "v\(version)",
          "body": "Release notes",
          "html_url": "https://example.test/releases/v\(version)",
          "draft": false,
          "prerelease": false,
          "assets": [
            {"name":"Perch-\(version).dmg","browser_download_url":"https://updates.test/Perch-\(version).dmg","size":100\(digestField)},
            {"name":"Perch-\(version).dmg.sha256","browser_download_url":"https://updates.test/Perch-\(version).dmg.sha256","size":82}
          ]
        }
        """
        return Data(json.utf8)
    }

    func testCheckPublishesAvailableRelease() {
        MockURLProtocol.handler = { _ in (200, [:], self.releaseJSON(version: "0.0.7")) }
        let controller = UpdateController(currentVersion: "0.0.6", feedURL: feedURL, session: session)
        controller.check(manual: true)
        waitUntil("update available phase") {
            if case .available(let release) = controller.phase { return release.version == "0.0.7" }
            return false
        }
        XCTAssertEqual(controller.availableRelease?.version, "0.0.7")
        XCTAssertEqual(controller.availableRelease?.expectedSHA256, String(repeating: "a", count: 64))
        XCTAssertEqual(controller.statusText, "Perch 0.0.7 is available.")
    }

    func testCheckReportsUpToDate() {
        MockURLProtocol.handler = { _ in (200, [:], self.releaseJSON(version: "0.0.6")) }
        let controller = UpdateController(currentVersion: "0.0.6", feedURL: feedURL, session: session)
        controller.check(manual: true)
        waitUntil("up to date phase") { controller.phase == .upToDate }
        XCTAssertNil(controller.availableRelease)
    }

    func testManualHTTPFailureSurfacesError() {
        MockURLProtocol.handler = { _ in (500, [:], Data()) }
        let controller = UpdateController(currentVersion: "0.0.6", feedURL: feedURL, session: session)
        controller.check(manual: true)
        waitUntil("manual failure phase") {
            if case .failed(let message) = controller.phase { return message.contains("HTTP 500") }
            return false
        }
    }

    func testAutomaticHTTPFailureStaysQuiet() {
        MockURLProtocol.handler = { _ in (500, [:], Data()) }
        let controller = UpdateController(currentVersion: "0.0.6", feedURL: feedURL, session: session)
        controller.check(manual: false)
        waitUntil("automatic failure settles") {
            if case .checking = controller.phase { return false }
            return controller.phase == .idle
        }
    }

    func testDownloadWithChecksumMismatchFailsBeforeInstalling() {
        let wrongHash = String(repeating: "0", count: 64)
        MockURLProtocol.handler = { request in
            switch request.url?.path {
            case "/releases/latest":
                return (200, [:], self.releaseJSON(version: "0.0.7", checksum: wrongHash))
            case "/Perch-0.0.7.dmg":
                return (200, [:], Data("not a real dmg".utf8))
            case "/Perch-0.0.7.dmg.sha256":
                return (200, [:], Data("\(wrongHash)  Perch-0.0.7.dmg\n".utf8))
            default:
                return (404, [:], Data())
            }
        }
        let controller = UpdateController(currentVersion: "0.0.6", feedURL: feedURL, session: session)
        controller.check(manual: true)
        waitUntil("available before install") {
            if case .available(let release) = controller.phase { return release.version == "0.0.7" }
            return false
        }
        controller.installUpdate()
        waitUntil("checksum mismatch failure") {
            if case .failed(let message) = controller.phase { return message.contains("checksum") }
            return false
        }
        XCTAssertFalse(controller.isInstalling)
    }

    func testDownloadFetchesSeparateChecksumFileWhenDigestMissing() {
        let wrongHash = String(repeating: "0", count: 64)
        var requestedChecksum = false
        MockURLProtocol.handler = { request in
            switch request.url?.path {
            case "/releases/latest":
                return (200, [:], self.releaseJSON(version: "0.0.7", checksum: wrongHash, includeDigest: false))
            case "/Perch-0.0.7.dmg":
                return (200, [:], Data("not a real dmg".utf8))
            case "/Perch-0.0.7.dmg.sha256":
                requestedChecksum = true
                return (200, [:], Data("\(wrongHash)  Perch-0.0.7.dmg\n".utf8))
            default:
                return (404, [:], Data())
            }
        }
        let controller = UpdateController(currentVersion: "0.0.6", feedURL: feedURL, session: session)
        controller.check(manual: true)
        waitUntil("available before install") {
            if case .available(let release) = controller.phase { return release.version == "0.0.7" }
            return false
        }
        XCTAssertNil(controller.availableRelease?.expectedSHA256)
        XCTAssertNotNil(controller.availableRelease?.checksumURL)
        controller.installUpdate()
        waitUntil("checksum file fetch and mismatch") {
            if case .failed(let message) = controller.phase { return message.contains("checksum") }
            return false
        }
        XCTAssertTrue(requestedChecksum)
    }
}
