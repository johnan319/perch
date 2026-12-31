import XCTest
@testable import Perch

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
