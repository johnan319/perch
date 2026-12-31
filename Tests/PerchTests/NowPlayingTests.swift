import XCTest
@testable import Perch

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
