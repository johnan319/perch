import AppKit
import Combine
import CryptoKit
import Foundation

struct UpdateRelease: Equatable {
    let version: String
    let tagName: String
    let dmgURL: URL
    let checksumURL: URL?
    let expectedSHA256: String?
    let size: Int64
    let notes: String?
    let pageURL: URL?
}

enum UpdatePhase: Equatable {
    case idle
    case checking
    case upToDate
    case available(UpdateRelease)
    case downloading(UpdateRelease)
    case verifying(UpdateRelease)
    case installing(UpdateRelease)
    case failed(String)
}

/// Checks GitHub Releases for a newer Perch and installs it from inside the app.
///
/// Detection is a pull model: check on launch, every six hours, and after wake. Installing
/// downloads the release DMG, verifies its SHA-256, validates the app bundle, stages it beside
/// the current bundle, then exits while a small shell helper swaps the bundle and reopens Perch.
final class UpdateController: ObservableObject {
    static let defaultFeedURL = URL(string: "https://api.github.com/repos/johnan319/perch/releases/latest")!

    @Published private(set) var phase: UpdatePhase = .idle
    @Published private(set) var availableRelease: UpdateRelease?

    let currentVersion: String
    private let feedURL: URL
    private let session: URLSession
    private var timer: Timer?
    private var wakeObserver: NSObjectProtocol?
    private var started = false
    private var isChecking = false
    private var lastCheck: Date?
    private var workDirectory: URL?
    private var mountPoint: URL?
    private var stagedApp: URL?

    init(currentVersion: String? = nil,
         feedURL: URL? = nil,
         session: URLSession = .shared) {
        let version = currentVersion
            ?? Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
            ?? "0.0.0"
        self.currentVersion = version
        if let override = ProcessInfo.processInfo.environment["PERCH_UPDATE_FEED_URL"],
           let url = URL(string: override) {
            self.feedURL = url
        } else {
            self.feedURL = feedURL ?? Self.defaultFeedURL
        }
        self.session = session
    }

    deinit {
        timer?.invalidate()
        if let wakeObserver { NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver) }
    }

    var isInstalling: Bool {
        switch phase {
        case .downloading, .verifying, .installing: return true
        default: return false
        }
    }

    var isBusy: Bool {
        if isChecking { return true }
        switch phase {
        case .checking, .downloading, .verifying, .installing: return true
        default: return false
        }
    }

    var statusText: String {
        switch phase {
        case .idle:
            return "Perch checks for updates automatically."
        case .checking:
            return "Checking for updates…"
        case .upToDate:
            return "Perch \(currentVersion) is up to date."
        case .available(let release):
            return "Perch \(release.version) is available."
        case .downloading(let release):
            return "Downloading Perch \(release.version)…"
        case .verifying(let release):
            return "Verifying Perch \(release.version)…"
        case .installing(let release):
            return "Installing Perch \(release.version) and relaunching…"
        case .failed(let message):
            return message
        }
    }

    // MARK: Scheduling

    func start() {
        guard !started else { return }
        started = true
        let defaultDelay: TimeInterval = feedURL == Self.defaultFeedURL ? 3.5 : 0.5
        let delay = Double(ProcessInfo.processInfo.environment["PERCH_UPDATE_CHECK_DELAY"] ?? "") ?? defaultDelay
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            self?.check(manual: false)
        }
        let t = Timer(timeInterval: 6 * 60 * 60, target: self, selector: #selector(periodicCheck), userInfo: nil, repeats: true)
        RunLoop.main.add(t, forMode: .common)
        timer = t
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            if let last = self.lastCheck, Date().timeIntervalSince(last) < 60 * 60 { return }
            self.check(manual: false)
        }
    }

    @objc private func periodicCheck() { check(manual: false) }

    // MARK: Checking

    func check(manual: Bool) {
        guard !isChecking, !isInstalling else { return }
        isChecking = true
        let previous = phase
        phase = .checking

        var request = URLRequest(url: feedURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.setValue("Perch/\(currentVersion) (macOS)", forHTTPHeaderField: "User-Agent")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")

        session.dataTask(with: request) { [weak self] data, response, error in
            DispatchQueue.main.async {
                guard let self else { return }
                self.isChecking = false
                self.lastCheck = Date()
                if let error {
                    self.failCheck("Couldn't check for updates: \(error.localizedDescription)", previous: previous, manual: manual)
                    return
                }
                guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                    let code = (response as? HTTPURLResponse)?.statusCode ?? 0
                    self.failCheck("Update check failed (HTTP \(code)).", previous: previous, manual: manual)
                    return
                }
                guard let data, let release = Self.parseRelease(data) else {
                    self.failCheck("The latest release has no downloadable Perch DMG.", previous: previous, manual: manual)
                    return
                }
                if Self.compareVersions(release.version, self.currentVersion) == .orderedDescending {
                    self.availableRelease = release
                    self.phase = .available(release)
                    dbg("update check available \(release.version)")
                } else {
                    self.availableRelease = nil
                    self.phase = .upToDate
                    dbg("update check up to date \(self.currentVersion)")
                }
            }
        }.resume()
    }

    private func failCheck(_ message: String, previous: UpdatePhase, manual: Bool) {
        dbg("update check failed: \(message)")
        if manual {
            phase = .failed(message)
            return
        }
        // Keep an already-known available update; otherwise stay quiet on background failures.
        switch previous {
        case .available, .failed:
            phase = previous
        default:
            phase = .idle
        }
    }

    // MARK: Parsing / version comparison (testable)

    private struct GitHubRelease: Decodable {
        let tag_name: String
        let body: String?
        let html_url: String?
        let draft: Bool?
        let prerelease: Bool?
        let assets: [GitHubAsset]?
    }

    private struct GitHubAsset: Decodable {
        let name: String
        let browser_download_url: String
        let size: Int64?
        let digest: String?
    }

    static func parseRelease(_ data: Data) -> UpdateRelease? {
        guard let github = try? JSONDecoder().decode(GitHubRelease.self, from: data) else { return nil }
        let tag = github.tag_name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !tag.isEmpty else { return nil }
        let version = normalizedVersion(tag)
        guard !version.isEmpty else { return nil }
        let assets = github.assets ?? []
        let dmg = assets.first { asset in
            let lower = asset.name.lowercased()
            return lower.hasPrefix("perch-") && lower.hasSuffix(".dmg")
        } ?? assets.first { $0.name.lowercased().hasSuffix(".dmg") }
        guard let dmg, let dmgURL = URL(string: dmg.browser_download_url) else { return nil }
        let checksumAsset = assets.first { asset in
            asset.name == dmg.name + ".sha256" || asset.name.lowercased().hasSuffix(".dmg.sha256")
        }
        let checksumURL = checksumAsset.flatMap { URL(string: $0.browser_download_url) }
        var expected: String?
        if let digest = dmg.digest?.lowercased(), digest.hasPrefix("sha256:") {
            let candidate = String(digest.dropFirst("sha256:".count))
            if isSHA256(candidate) { expected = candidate }
        }
        return UpdateRelease(version: version,
                             tagName: tag,
                             dmgURL: dmgURL,
                             checksumURL: checksumURL,
                             expectedSHA256: expected,
                             size: dmg.size ?? 0,
                             notes: github.body,
                             pageURL: github.html_url.flatMap(URL.init(string:)))
    }

    static func normalizedVersion(_ raw: String) -> String {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("v") || value.hasPrefix("V") { value.removeFirst() }
        return value
    }

    static func compareVersions(_ lhs: String, _ rhs: String) -> ComparisonResult {
        let left = versionComponents(lhs)
        let right = versionComponents(rhs)
        let count = max(left.count, right.count)
        for index in 0..<count {
            let l = index < left.count ? left[index] : 0
            let r = index < right.count ? right[index] : 0
            if l < r { return .orderedAscending }
            if l > r { return .orderedDescending }
        }
        return .orderedSame
    }

    private static func versionComponents(_ raw: String) -> [Int] {
        normalizedVersion(raw).split(separator: ".", omittingEmptySubsequences: false).map { part in
            let digits = part.prefix { $0.isNumber }
            return Int(digits) ?? 0
        }
    }

    static func parseChecksum(_ data: Data) -> String? {
        guard let text = String(data: data, encoding: .utf8) else { return nil }
        for token in text.split(whereSeparator: { $0.isWhitespace }) {
            let candidate = token.lowercased()
            if isSHA256(candidate) { return candidate }
        }
        return nil
    }

    private static func isSHA256(_ value: String) -> Bool {
        value.count == 64 && value.allSatisfy { $0.isHexDigit }
    }

    // MARK: Downloading and installing

    func installUpdate() {
        guard let release = availableRelease, !isInstalling else { return }
        dbg("update install start \(release.version)")
        phase = .downloading(release)
        let work = FileManager.default.temporaryDirectory
            .appendingPathComponent("PerchUpdate-\(UUID().uuidString)", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        } catch {
            fail("Couldn't prepare update: \(error.localizedDescription)")
            return
        }
        workDirectory = work
        let dmgURL = work.appendingPathComponent("Perch-\(release.version).dmg")

        session.downloadTask(with: release.dmgURL) { [weak self] tempURL, response, error in
            guard let self else { return }
            if let error {
                DispatchQueue.main.async { self.fail("Download failed: \(error.localizedDescription)") }
                return
            }
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                DispatchQueue.main.async { self.fail("Download failed (HTTP \(http.statusCode)).") }
                return
            }
            guard let tempURL else {
                DispatchQueue.main.async { self.fail("Download failed: no file received.") }
                return
            }
            do {
                try FileManager.default.moveItem(at: tempURL, to: dmgURL)
            } catch {
                DispatchQueue.main.async { self.fail("Couldn't save the update: \(error.localizedDescription)") }
                return
            }
            DispatchQueue.main.async {
                self.phase = .verifying(release)
                self.fetchExpectedChecksum(for: release) { [weak self] result in
                    guard let self else { return }
                    switch result {
                    case .failure(let error):
                        self.fail(error.localizedDescription)
                    case .success(let expected):
                        DispatchQueue.global(qos: .userInitiated).async {
                            self.verifyAndStage(release: release, dmgURL: dmgURL, expectedChecksum: expected)
                        }
                    }
                }
            }
        }.resume()
    }

    private func verifyAndStage(release: UpdateRelease, dmgURL: URL, expectedChecksum: String) {
        do {
            let actual = try Self.sha256(of: dmgURL)
            guard actual == expectedChecksum else {
                throw UpdateError("Update checksum did not match. Download cancelled.")
            }

            let mounted = try mount(dmgURL: dmgURL, release: release)
            defer {
                try? Self.runProcess("/usr/bin/hdiutil", ["detach", mounted.path], quiet: true)
                if let mountPoint { try? FileManager.default.removeItem(at: mountPoint) }
                mountPoint = nil
            }

            let sourceApp = mounted.appendingPathComponent("Perch.app", isDirectory: true)
            guard FileManager.default.fileExists(atPath: sourceApp.path) else {
                throw UpdateError("The update DMG does not contain Perch.app.")
            }
            let infoURL = sourceApp.appendingPathComponent("Contents/Info.plist")
            guard let info = NSDictionary(contentsOf: infoURL) as? [String: Any],
                  let bundleID = info["CFBundleIdentifier"] as? String,
                  bundleID == Bundle.main.bundleIdentifier else {
                throw UpdateError("The update is not a compatible Perch app.")
            }
            if let bundledVersion = info["CFBundleShortVersionString"] as? String {
                guard Self.compareVersions(bundledVersion, release.version) == .orderedSame else {
                    throw UpdateError("The update app version does not match the release.")
                }
            }
            do {
                try Self.runProcess("/usr/bin/codesign", ["--verify", "--deep", "--strict", sourceApp.path])
            } catch {
                throw UpdateError("The update app failed its code-signature check.")
            }

            let destination = Bundle.main.bundleURL.standardizedFileURL
            let parent = destination.deletingLastPathComponent()
            guard FileManager.default.isWritableFile(atPath: parent.path) else {
                throw UpdateError("Perch can't write to \(parent.path). Move Perch to /Applications or check permissions.")
            }
            let staged = parent.appendingPathComponent(".Perch-update-\(UUID().uuidString).app", isDirectory: true)
            try Self.runProcess("/usr/bin/ditto", [sourceApp.path, staged.path], quiet: true)
            stagedApp = staged

            let scriptURL = try makeInstallScript(work: workDirectory ?? dmgURL.deletingLastPathComponent())
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/sh")
            process.arguments = [
                scriptURL.path,
                String(ProcessInfo.processInfo.processIdentifier),
                destination.path,
                staged.path,
                (workDirectory ?? dmgURL.deletingLastPathComponent()).path
            ]
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            try process.run()

            DispatchQueue.main.async {
                self.phase = .installing(release)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    NSApp.terminate(nil)
                }
            }
        } catch {
            DispatchQueue.main.async { self.fail(error.localizedDescription) }
        }
    }

    private func fetchExpectedChecksum(for release: UpdateRelease,
                                       completion: @escaping (Result<String, Error>) -> Void) {
        if let expected = release.expectedSHA256 {
            completion(.success(expected))
            return
        }
        guard let checksumURL = release.checksumURL else {
            completion(.failure(UpdateError("The release has no SHA-256 checksum file.")))
            return
        }
        session.dataTask(with: checksumURL) { data, response, error in
            DispatchQueue.main.async {
                if let error {
                    completion(.failure(UpdateError("Couldn't fetch checksum: \(error.localizedDescription)")))
                    return
                }
                if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                    completion(.failure(UpdateError("Couldn't fetch checksum (HTTP \(http.statusCode)).")))
                    return
                }
                guard let data, let checksum = Self.parseChecksum(data) else {
                    completion(.failure(UpdateError("Could not read the release checksum.")))
                    return
                }
                completion(.success(checksum))
            }
        }.resume()
    }

    private func mount(dmgURL: URL, release: UpdateRelease) throws -> URL {
        let mount = FileManager.default.temporaryDirectory
            .appendingPathComponent("PerchMount-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: mount, withIntermediateDirectories: true)
        mountPoint = mount
        do {
            try Self.runProcess("/usr/bin/hdiutil", [
                "attach", dmgURL.path,
                "-nobrowse", "-readonly", "-noautoopen",
                "-mountpoint", mount.path
            ], quiet: true)
        } catch {
            throw UpdateError("Couldn't mount the update DMG.")
        }
        return mount
    }

    private func makeInstallScript(work: URL) throws -> URL {
        let scriptURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("perch-update-\(UUID().uuidString).sh")
        let script = """
        #!/bin/sh
        PID="$1"
        DEST="$2"
        STAGED="$3"
        WORK="$4"
        SCRIPT="$0"
        while kill -0 "$PID" 2>/dev/null; do sleep 0.1; done
        sleep 0.15
        OLD="${DEST}.old-$$"
        if mv "$DEST" "$OLD" 2>/dev/null; then
          if mv "$STAGED" "$DEST" 2>/dev/null; then
            rm -rf "$OLD"
          else
            mv "$OLD" "$DEST" 2>/dev/null || true
            exit 1
          fi
        else
          exit 1
        fi
        xattr -dr com.apple.quarantine "$DEST" >/dev/null 2>&1 || true
        open "$DEST"
        rm -rf "$WORK"
        rm -f "$SCRIPT"
        """
        try script.write(to: scriptURL, atomically: true, encoding: .utf8)
        return scriptURL
    }

    private func fail(_ message: String) {
        dbg("update install failed: \(message)")
        cleanup()
        phase = .failed(message)
    }

    private func cleanup() {
        if let stagedApp { try? FileManager.default.removeItem(at: stagedApp) }
        stagedApp = nil
        if let mountPoint { try? FileManager.default.removeItem(at: mountPoint) }
        mountPoint = nil
        if let workDirectory { try? FileManager.default.removeItem(at: workDirectory) }
        workDirectory = nil
    }

    // MARK: Helpers

    private struct UpdateError: LocalizedError {
        let message: String
        init(_ message: String) { self.message = message }
        var errorDescription: String? { message }
    }

    private static func runProcess(_ executable: String, _ arguments: [String], quiet: Bool = false) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = quiet ? FileHandle.nullDevice : pipe
        process.standardError = quiet ? FileHandle.nullDevice : pipe
        try process.run()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            let output = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            throw UpdateError(output.isEmpty ? "\(executable) failed." : output)
        }
    }

    private static func sha256(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            let data = try handle.read(upToCount: 1024 * 1024) ?? Data()
            if data.isEmpty { break }
            hasher.update(data: data)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
