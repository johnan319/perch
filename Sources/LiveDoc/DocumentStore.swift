import Foundation
import Combine

struct DocTask: Identifiable, Equatable {
    let id: String
    let lineIndex: Int
    let text: String
    let isDone: Bool
    let isNow: Bool
    let indent: String
}

/// A file-backed checklist. The Markdown file is the only source of truth:
/// every mutation is a minimal text replacement followed by an atomic write.
final class DocumentStore: ObservableObject {
    @Published private(set) var tasks: [DocTask] = []
    @Published private(set) var title: String = "Today"
    @Published private(set) var fileURL: URL?
    @Published private(set) var documentText: String = ""
    @Published private(set) var lastError: String?
    /// A human notice shown in the island after a stale local edit was refused.
    @Published private(set) var conflictNotice: String?

    private struct EditRecord {
        let before: String
        let after: String
        let actionName: String
    }
    private var undoStack: [EditRecord] = []
    private var redoStack: [EditRecord] = []

    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }
    var undoActionName: String? { undoStack.last?.actionName }
    var redoActionName: String? { redoStack.last?.actionName }

    private var watcher: DirectoryWatcher?
    private var reloadWork: DispatchWorkItem?
    private let defaults = UserDefaults.standard

    static let taskRegex = try! NSRegularExpression(
        pattern: #"^([ \t]*)(?:[-*+]|[0-9]+[.)])[ \t]+\[([ xX])\][ \t]+(.*)$"#)
    static let headingRegex = try! NSRegularExpression(
        pattern: #"^#{1,2}[ \t]+(.+?)[ \t]*$"#)

    init() { loadInitial() }

    /// Test / preview seam: point the store at an explicit file instead of the saved document.
    init(documentURL: URL) { openDocument(documentURL, persist: false) }

    deinit { watcher?.stop() }

    // MARK: Loading

    private func loadInitial() {
        let fm = FileManager.default
        if let override = ProcessInfo.processInfo.environment["LIVEDOC_DATA_DIR"], !override.isEmpty {
            // Development/sandbox override: always use a document inside this directory.
            createDemoDocument(force: false)
            return
        }
        if let path = defaults.string(forKey: "livedoc.documentPath"), fm.fileExists(atPath: path) {
            openDocument(URL(fileURLWithPath: path), persist: false)
        } else {
            createDemoDocument(force: false)
        }
    }

    /// The default, human-readable demo document.
    static var demoText: String {
        let day = DateFormatter()
        day.dateFormat = "EEEE"
        return """
        # \(day.string(from: Date()))

        - [ ] Ship the LiveDoc motion spike !now
        - [ ] Reply to Sam
        - [ ] Sketch the compact state
        - [x] Standup notes
        """
    }

    static var dataDirectory: URL {
        if let override = ProcessInfo.processInfo.environment["LIVEDOC_DATA_DIR"], !override.isEmpty {
            return URL(fileURLWithPath: override, isDirectory: true)
        }
        return FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("LiveDoc", isDirectory: true)
    }

    func createDemoDocument(force: Bool = true) {
        let fm = FileManager.default
        let dir = DocumentStore.dataDirectory
        do { try fm.createDirectory(at: dir, withIntermediateDirectories: true) }
        catch { dbg("createDir failed: \(error)"); lastError = error.localizedDescription }
        let url = dir.appendingPathComponent("Today.md")
        if force || !fm.fileExists(atPath: url.path) {
            do { try (DocumentStore.demoText + "\n").write(to: url, atomically: true, encoding: .utf8) }
            catch { dbg("demo write failed: \(error)"); lastError = error.localizedDescription }
        }
        dbg("opening demo doc at \(url.path)")
        openDocument(url)
    }

    func openDocument(_ url: URL, persist: Bool = true) {
        watcher?.stop()
        fileURL = url
        documentText = ""
        clearHistory()
        conflictNotice = nil
        reloadFromDisk(force: true)
        startWatcher(for: url)
        if persist { defaults.set(url.path, forKey: "livedoc.documentPath") }
    }

    // MARK: Reading

    private func readText() -> String? {
        guard let url = fileURL else { return nil }
        return try? String(contentsOf: url, encoding: .utf8)
    }

    private func reloadFromDisk(force: Bool) {
        guard let url = fileURL, let text = try? String(contentsOf: url, encoding: .utf8) else { return }
        if !force && text == documentText { return }
        // The disk is the source of truth. A reload invalidates any local undo/redo chain so an
        // old snapshot can never overwrite a change made by another editor.
        clearHistory()
        documentText = text
        let parsed = DocumentStore.parse(text)
        title = parsed.title
        tasks = parsed.tasks
        lastError = nil
    }

    private func scheduleReload() {
        reloadWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.reloadFromDisk(force: false) }
        reloadWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12, execute: work)
    }

    private func startWatcher(for url: URL) {
        let w = DirectoryWatcher { [weak self] in
            DispatchQueue.main.async {
                guard let self else { return }
                self.scheduleReload()
                // Re-open the watch: an atomic save may have replaced the file inode.
                if let current = self.fileURL { self.startWatcher(for: current) }
            }
        }
        w.start(watching: url)
        watcher = w
    }

    // MARK: Parsing

    static func parse(_ text: String) -> (title: String, tasks: [DocTask]) {
        let lines = text.components(separatedBy: "\n").map { $0.hasSuffix("\r") ? String($0.dropLast()) : $0 }
        var title = "Today"
        var gotTitle = false
        var result: [DocTask] = []

        for (i, line) in lines.enumerated() {
            let ns = line as NSString
            let full = NSRange(location: 0, length: ns.length)
            if !gotTitle, let hm = headingRegex.firstMatch(in: line, range: full) {
                title = ns.substring(with: hm.range(at: 1)).trimmingCharacters(in: .whitespaces)
                gotTitle = true
            }
            guard let m = taskRegex.firstMatch(in: line, range: full) else { continue }
            let indent = ns.substring(with: m.range(at: 1))
            let mark = ns.substring(with: m.range(at: 2))
            var body = ns.substring(with: m.range(at: 3)).trimmingCharacters(in: .whitespaces)
            var isNow = false
            if body.hasSuffix("!now") {
                let before = body.dropLast(4)
                if before.last?.isWhitespace == true {
                    isNow = true
                    body = String(before).trimmingCharacters(in: .whitespaces)
                }
            }
            result.append(DocTask(id: "\(i)|\(body)", lineIndex: i, text: body,
                                  isDone: mark.lowercased() == "x", isNow: isNow, indent: indent))
        }
        return (title.isEmpty ? "Today" : title, result)
    }

    // MARK: Mutating (minimal source-range replacements)

    private func clearHistory() {
        undoStack.removeAll()
        redoStack.removeAll()
    }

    /// Returns false (and replaces the view with the disk version) if the file changed under us.
    /// We deliberately do not merge two different edits: the Markdown file is user data, so retrying
    /// after seeing the latest content is safer than silently clobbering an external change.
    private func reconcileBeforeMutation() -> Bool {
        guard let live = readText() else {
            lastError = "Could not read the document."
            return false
        }
        if live != documentText {
            reloadFromDisk(force: true)
            conflictNotice = "The file changed on disk. Reloaded the latest version — try again."
            return false
        }
        conflictNotice = nil
        return true
    }

    @discardableResult
    private func replaceText(_ newText: String) -> Bool {
        guard let url = fileURL else { return false }
        do {
            try newText.write(to: url, atomically: true, encoding: .utf8)
            documentText = newText
            let parsed = DocumentStore.parse(newText)
            title = parsed.title
            tasks = parsed.tasks
            lastError = nil
            conflictNotice = nil
            return true
        } catch {
            lastError = error.localizedDescription
            return false
        }
    }

    /// Perform a user mutation as one undoable step. Callers must first call reconcileBeforeMutation.
    private func commitMutation(_ newText: String, actionName: String) {
        let before = documentText
        guard replaceText(newText) else { return }
        undoStack.append(EditRecord(before: before, after: newText, actionName: actionName))
        redoStack.removeAll()
    }

    func dismissConflictNotice() { conflictNotice = nil }

    /// Screenshot-only seam for the `LIVEDOC_CONFLICT` debug environment variable.
    func injectDebugConflictNotice() {
        conflictNotice = "The file changed on disk. Reloaded the latest version — try again."
    }

    /// Undo a checkbox / text / add operation. If another editor changed the file since that
    /// operation, the undo is refused and the latest disk content is loaded instead.
    @discardableResult
    func undo() -> Bool { performHistory(undo: true) }

    @discardableResult
    func redo() -> Bool { performHistory(undo: false) }

    private func performHistory(undo: Bool) -> Bool {
        let record = undo ? undoStack.last : redoStack.last
        guard let record else { return false }
        guard let live = readText(), live == documentText else {
            reloadFromDisk(force: true)
            conflictNotice = "The file changed on disk. Reloaded the latest version."
            return false
        }
        let expected = undo ? record.after : record.before
        guard live == expected else {
            reloadFromDisk(force: true)
            conflictNotice = "The file changed on disk. Reloaded the latest version."
            return false
        }

        if undo { undoStack.removeLast() } else { redoStack.removeLast() }
        guard replaceText(undo ? record.before : record.after) else { return false }
        // Keep the record on the opposite stack so the inverse operation is available.
        if undo { redoStack.append(record) } else { undoStack.append(record) }
        conflictNotice = nil
        return true
    }

    /// Toggle exactly the bracket character at the task's source line.
    func toggle(id: String) {
        guard reconcileBeforeMutation() else { return }
        guard let text = readText() else { return }
        let parsed = DocumentStore.parse(text)
        guard let task = parsed.tasks.first(where: { $0.id == id }) else { reloadFromDisk(force: true); return }
        var lines = text.components(separatedBy: "\n")
        guard task.lineIndex < lines.count else { return }
        let line = lines[task.lineIndex]
        let ns = line as NSString
        let full = NSRange(location: 0, length: ns.length)
        guard let m = DocumentStore.taskRegex.firstMatch(in: line, range: full) else { return }
        let old = ns.substring(with: m.range(at: 2)).lowercased() == "x" ? "x" : " "
        let mutable = NSMutableString(string: line)
        mutable.replaceCharacters(in: m.range(at: 2), with: old == "x" ? " " : "x")
        lines[task.lineIndex] = mutable as String
        commitMutation(lines.joined(separator: "\n"), actionName: "Toggle Task")
    }

    /// Add a task as a new checklist line at the end of the document.
    func addTask(text: String) {
        guard reconcileBeforeMutation() else { return }
        let clean = text.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        var newText = readText() ?? ""
        if newText.isEmpty { newText = "# Today\n" }
        if !newText.hasSuffix("\n") { newText += "\n" }
        newText += "- [ ] \(clean)\n"
        commitMutation(newText, actionName: "Add Task")
    }

    /// Replace the text portion of a task, keeping its bullet, checkbox and !now marker.
    func updateText(id: String, text newBody: String) {
        guard reconcileBeforeMutation() else { return }
        let clean = newBody.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, let text = readText() else { return }
        let parsed = DocumentStore.parse(text)
        guard let task = parsed.tasks.first(where: { $0.id == id }) else { return }
        var lines = text.components(separatedBy: "\n")
        guard task.lineIndex < lines.count else { return }
        let line = lines[task.lineIndex]
        let ns = line as NSString
        let full = NSRange(location: 0, length: ns.length)
        guard let m = DocumentStore.taskRegex.firstMatch(in: line, range: full) else { return }
        let replacement = clean + (task.isNow ? " !now" : "")
        let mutable = NSMutableString(string: line)
        mutable.replaceCharacters(in: m.range(at: 3), with: replacement)
        lines[task.lineIndex] = mutable as String
        commitMutation(lines.joined(separator: "\n"), actionName: "Edit Task")
    }

    /// Remove the task's source line. The text around it is untouched; undo restores the line.
    func deleteTask(id: String) {
        guard reconcileBeforeMutation() else { return }
        guard let text = readText() else { return }
        let parsed = DocumentStore.parse(text)
        guard let task = parsed.tasks.first(where: { $0.id == id }) else { reloadFromDisk(force: true); return }
        var lines = text.components(separatedBy: "\n")
        guard task.lineIndex < lines.count else { return }
        lines.remove(at: task.lineIndex)
        commitMutation(lines.joined(separator: "\n"), actionName: "Delete Task")
    }
}

// MARK: - Directory watcher

/// Watches the document's directory (editors often replace files atomically rather than writing in place).
final class DirectoryWatcher {
    private var dirSource: DispatchSourceFileSystemObject?
    private var fileSource: DispatchSourceFileSystemObject?
    private let onChange: () -> Void
    private let queue = DispatchQueue(label: "livedoc.filewatcher")

    init(onChange: @escaping () -> Void) { self.onChange = onChange }

    func start(watching file: URL) {
        stop()
        // Direct writes to the existing file (in-place edits).
        let ffd = open(file.path, O_EVTONLY)
        if ffd >= 0 {
            let s = makeSource(ffd)
            fileSource = s
            s.resume()
        }
        // Atomic replacements, deletions and renames happen at the directory level.
        let dfd = open(file.deletingLastPathComponent().path, O_EVTONLY)
        if dfd >= 0 {
            let s = makeSource(dfd)
            dirSource = s
            s.resume()
        }
    }

    private func makeSource(_ fd: Int32) -> DispatchSourceFileSystemObject {
        let s = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .rename, .delete, .attrib, .extend],
            queue: queue)
        s.setEventHandler { [weak self] in self?.onChange() }
        s.setCancelHandler { close(fd) }
        return s
    }

    func stop() {
        fileSource?.cancel(); fileSource = nil
        dirSource?.cancel(); dirSource = nil
    }

    deinit { stop() }
}
