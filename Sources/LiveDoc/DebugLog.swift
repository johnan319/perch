import Foundation

/// Tiny append-only file logger enabled by LIVEDOC_LOG (development only).
func dbg(_ message: String) {
    guard let path = ProcessInfo.processInfo.environment["LIVEDOC_LOG"], !path.isEmpty else { return }
    let line = "\(Date().timeIntervalSince1970) \(message)\n"
    guard let data = line.data(using: .utf8) else { return }
    let fm = FileManager.default
    if !fm.fileExists(atPath: path) { fm.createFile(atPath: path, contents: data) }
    else if let h = FileHandle(forWritingAtPath: path) {
        h.seekToEndOfFile(); h.write(data); try? h.close()
    }
}
