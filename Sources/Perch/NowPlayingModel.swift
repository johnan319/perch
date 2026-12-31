import Foundation
import AppKit
import Combine

/// One snapshot of the system's Now Playing state.
struct NowPlaying {
    var title: String
    var artist: String
    var album: String
    var duration: TimeInterval
    var elapsedAtFetch: TimeInterval
    var playbackRate: Double
    var isPlaying: Bool
    var artworkData: Data?
    var bundleIdentifier: String
    var fetchedAt: Date
    /// MediaRemote reports whether the current app can actually service these commands.
    var canNext: Bool = true
    var canPrevious: Bool = true

    var sourceName: String {
        let id = bundleIdentifier.lowercased()
        if id.contains("spotify") { return "Spotify" }
        if id.contains("music") { return "Music" }
        if id.contains("podcasts") { return "Podcasts" }
        if id.contains("tv") || id.contains("com.apple.videos") { return "TV" }
        if id.isEmpty { return "Now Playing" }
        return bundleIdentifier.split(separator: ".").last.map(String.init) ?? "Now Playing"
    }

    func elapsed(at date: Date) -> TimeInterval {
        let rate = isPlaying ? max(0, playbackRate) : 0
        let delta = max(0, date.timeIntervalSince(fetchedAt)) * rate
        let value = elapsedAtFetch + delta
        if duration > 0 { return min(duration, max(0, value)) }
        return max(0, value)
    }

    var timeRemaining: TimeInterval { max(0, duration - elapsedAtFetch) }
}

/// Reads the system Now Playing state through MediaRemoteAdapter.
///
/// Since macOS 15.4 a regular app cannot read MediaRemote metadata on its own; the bundled adapter routes the
/// call through /usr/bin/perl (an entitled system binary) and returns JSON. The adapter is polled gently
/// (no more than once every 1.5 s); the result is published on the main queue.
final class NowPlayingSource: NSObject, ObservableObject {
    @Published private(set) var nowPlaying: NowPlaying?

    private var timer: Timer?
    private var isFetching = false
    private let scriptURL: URL?
    private let frameworkURL: URL?
    private let worker = DispatchQueue(label: "perch.nowplaying", qos: .utility)
    private var lastFailureLog = Date.distantPast

    override init() {
        let resources = Bundle.main.resourceURL
        let script = resources?.appendingPathComponent("mediaremote-adapter.pl")
        let framework = resources?.appendingPathComponent("MediaRemoteAdapter.framework")
        if let script, let framework,
           FileManager.default.fileExists(atPath: script.path),
           FileManager.default.fileExists(atPath: framework.path) {
            scriptURL = script
            frameworkURL = framework
        } else {
            scriptURL = nil
            frameworkURL = nil
        }
        super.init()
        if ProcessInfo.processInfo.environment["PERCH_FAKE_NOWPLAYING"] == "1" {
            let fake = Self.fakeNowPlaying()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in self?.nowPlaying = fake }
            return
        }
        refresh()
        let t = Timer(timeInterval: 1.5, target: self, selector: #selector(poll), userInfo: nil, repeats: true)
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    deinit { timer?.invalidate() }

    @objc private func poll() { refresh() }

    // MARK: Controls

    func togglePlayPause() { send(command: 2); scheduleFollowup() }
    func next() { send(command: 4); scheduleFollowup() }
    func previous() { send(command: 5); scheduleFollowup() }

    private func scheduleFollowup() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { [weak self] in self?.refresh() }
    }

    private func send(command: Int) {
        guard let scriptURL, let frameworkURL else { return }
        worker.async {
            Self.runAdapter(script: scriptURL, framework: frameworkURL, arguments: ["send", String(command)])
        }
    }

    // MARK: Polling

    private func refresh() {
        guard !isFetching, let scriptURL, let frameworkURL else { return }
        isFetching = true
        worker.async { [weak self] in
            let data = Self.runAdapter(script: scriptURL, framework: frameworkURL, arguments: ["get", "--now"])
            let parsed = data.flatMap(Self.parse)
            DispatchQueue.main.async {
                guard let self else { return }
                self.isFetching = false
                if let parsed {
                    self.nowPlaying = Self.preservingArtwork(for: parsed, previous: self.nowPlaying)
                } else if self.nowPlaying != nil {
                    self.nowPlaying = nil
                }
            }
        }
    }

    /// The adapter sometimes omits `artworkData` on a poll even though the track has not changed.
    /// Keep the last decoded-data snapshot for the same track so the compact tile never flashes
    /// back to the placeholder music-note icon.
    static func preservingArtwork(for next: NowPlaying, previous: NowPlaying?) -> NowPlaying {
        guard let previous,
              previous.title == next.title,
              previous.artist == next.artist,
              previous.album == next.album,
              previous.bundleIdentifier == next.bundleIdentifier,
              let artwork = previous.artworkData else { return next }
        var merged = next
        merged.artworkData = artwork
        return merged
    }

    /// Returns stdout if the helper ran; nil means it failed (we keep the last snapshot rather than flashing empty).
    private static func runAdapter(script: URL, framework: URL, arguments: [String]) -> Data? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        p.arguments = [script.path, framework.path] + arguments
        let out = Pipe()
        p.standardOutput = out
        p.standardError = FileHandle.nullDevice
        do { try p.run() } catch { return nil }
        // Drain before waiting so a large artwork payload cannot block the pipe.
        let data = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        guard p.terminationStatus == 0 else { return nil }
        return data
    }

    private static func fakeNowPlaying() -> NowPlaying {
        var art: Data?
        if let path = ProcessInfo.processInfo.environment["PERCH_FAKE_ARTWORK"] { art = try? Data(contentsOf: URL(fileURLWithPath: path)) }
        return NowPlaying(title: "Green Light", artist: "Lorde", album: "Melodrama",
                          duration: 234, elapsedAtFetch: 54, playbackRate: 1, isPlaying: true,
                          artworkData: art, bundleIdentifier: "com.spotify.client", fetchedAt: Date())
    }

    static func parse(_ data: Data) -> NowPlaying? {
        guard let text = String(data: data, encoding: .utf8) else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != "null" else { return nil }
        guard let obj = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]),
              let dict = obj as? [String: Any] else { return nil }

        func str(_ key: String) -> String {
            if let s = dict[key] as? String { return s }
            return ""
        }
        func num(_ key: String) -> Double {
            if let n = dict[key] as? NSNumber { return n.doubleValue }
            if let n = dict[key] as? Double { return n }
            return 0
        }
        func flag(_ key: String) -> Bool {
            if let b = dict[key] as? Bool { return b }
            if let n = dict[key] as? NSNumber { return n.boolValue }
            return false
        }

        let title = str("title").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }

        var artwork: Data?
        if let b64 = dict["artworkData"] as? String, !b64.isEmpty {
            artwork = Data(base64Encoded: b64)
        }

        let elapsed = dict["elapsedTimeNow"] != nil ? num("elapsedTimeNow") : num("elapsedTime")
        let commands = dict["supportedCommands"] as? [[String: Any]] ?? []
        func commandEnabled(_ name: String) -> Bool {
            guard let command = commands.first(where: { $0["name"] as? String == name }) else { return true }
            if let b = command["enabled"] as? Bool { return b }
            if let n = command["enabled"] as? NSNumber { return n.boolValue }
            return true
        }
        return NowPlaying(title: title,
                          artist: str("artist"),
                          album: str("album"),
                          duration: num("duration"),
                          elapsedAtFetch: elapsed,
                          playbackRate: num("playbackRate"),
                          isPlaying: flag("playing"),
                          artworkData: artwork,
                          bundleIdentifier: str("bundleIdentifier"),
                          fetchedAt: Date(),
                          canNext: commandEnabled("NextTrack"),
                          canPrevious: commandEnabled("PreviousTrack"))
    }
}
