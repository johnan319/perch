import AppKit
import SwiftUI
import Combine

enum EditingField: Hashable {
    case add
    case task(String)
}

/// The single source of truth for everything the island shows or does.
final class AppModel: ObservableObject {
    let document: DocumentStore
    let timer: FocusTimer
    let media: NowPlayingSource

    @Published var metrics: NotchMetrics
    @Published var presentation: IslandPresentation = .dormant
    @Published var isPinned = false
    @Published var editingField: EditingField?
    @Published var newTaskText = ""
    @Published var draftTaskText = ""
    @Published var transientText: String?
    @Published var transientSubtitle: String?
    @Published var page: IslandPage = .today

    private var quickCapture = false
    private var transientWork: DispatchWorkItem?
    private var mediaWasPresent = false
    private var cancellables = Set<AnyCancellable>()

    init(metrics: NotchMetrics) {
        self.metrics = metrics
        self.document = DocumentStore()
        self.timer = FocusTimer()
        self.media = NowPlayingSource()

        // Forward document changes through the model so every island view observing the model refreshes.
        document.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)

        // The countdown ticks on the timer; views observing the model must refresh too.
        timer.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)

        media.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        media.$nowPlaying
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.mediaDidChange() }
            .store(in: &cancellables)

        timer.onFinish = { [weak self] in self?.timerDidFinish() }
        timer.$phase
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.syncBasePresentation() }
            .store(in: &cancellables)

        if timer.expiredWhileClosed {
            DispatchQueue.main.async { [weak self] in self?.timerDidFinish() }
        }
    }

    // MARK: Derived state

    var activeTask: DocTask? {
        document.tasks.first { $0.isNow && !$0.isDone } ?? document.tasks.first { !$0.isDone }
    }
    var doneCount: Int { document.tasks.filter { $0.isDone }.count }
    var totalCount: Int { document.tasks.count }
    var progressFraction: Double { totalCount == 0 ? 0 : Double(doneCount) / Double(totalCount) }
    var hasTasks: Bool { totalCount > 0 }
    var basePresentation: IslandPresentation {
        (timer.phase != .idle || (media.nowPlaying?.isPlaying ?? false)) ? .compact : .dormant
    }

    var nowPlaying: NowPlaying? { media.nowPlaying }

    private var pageAnimation: Animation { reduceMotion ? Motion.reduced : .easeInOut(duration: 0.16) }

    // Reduce Motion switches every state change to a short fade; no overshoot, no scaling.
    private var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    private var animOpen: Animation { reduceMotion ? Motion.reduced : Motion.open }
    private var animClose: Animation { reduceMotion ? Motion.reduced : Motion.close }
    private var animTick: Animation { reduceMotion ? Motion.reduced : Motion.tick }

    func layout() -> IslandLayout { layout(for: presentation) }

    // MARK: Presentation transitions

    private func setPresentation(_ target: IslandPresentation, animation: Animation) {
        guard target != presentation else { return }
        dbg("presentation \(presentation) -> \(target)")
        withAnimation(animation) { presentation = target }
    }

    private func mediaDidChange() {
        let present = media.nowPlaying != nil
        if present && !mediaWasPresent {
            withAnimation(pageAnimation) { page = .nowPlaying }
        } else if !present && page == .nowPlaying {
            withAnimation(pageAnimation) { page = .today }
        }
        mediaWasPresent = present
        syncBasePresentation()
    }

    func switchPage(_ target: IslandPage) {
        guard target != page else { return }
        if target == .nowPlaying && media.nowPlaying == nil { return }
        withAnimation(pageAnimation) { page = target }
    }

    func expand(pinned: Bool) {
        if pinned { isPinned = true }
        setPresentation(.expanded, animation: animOpen)
    }

    /// Retract to whichever collapsed state is appropriate for the timer right now.
    func collapse() {
        dbg("collapse called (presentation=\(presentation))")
        editingField = nil
        cancelTransient()
        isPinned = false
        quickCapture = false
        setPresentation(basePresentation, animation: animClose)
    }

    /// Only moves between compact and dormant; never interrupts an expanded island.
    func syncBasePresentation() {
        guard presentation != .expanded else { return }
        setPresentation(basePresentation, animation: basePresentation == .compact ? animOpen : animClose)
    }

    func togglePin() { isPinned.toggle() }

    // MARK: Document actions

    func toggleTask(_ task: DocTask) {
        withAnimation(animTick) { document.toggle(id: task.id) }
    }

    func beginEditing(_ field: EditingField) {
        if field == .add { newTaskText = "" }
        if case .task(let id) = field, let t = document.tasks.first(where: { $0.id == id }) {
            draftTaskText = t.text
        }
        isPinned = true
        editingField = field
    }

    func commitEditing() {
        switch editingField {
        case .add:
            let text = newTaskText
            if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                withAnimation(animOpen) { document.addTask(text: text) }
            }
            newTaskText = ""
        case .task(let id):
            let text = draftTaskText
            if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                document.updateText(id: id, text: text)
            }
        case .none:
            break
        }
        editingField = nil

        if quickCapture {
            quickCapture = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
                guard let self, self.presentation == .expanded, self.editingField == nil else { return }
                self.collapse()
            }
        }
    }

    func cancelEditing() {
        editingField = nil
        quickCapture = false
    }

    func escapePressed() {
        if editingField != nil {
            cancelEditing()
            return
        }
        if transientText != nil {
            dismissTransient()
            return
        }
        collapse()
    }

    /// From the menu or the global hotkey: expand and open the add field.
    func quickCaptureNow() {
        if page != .today { page = .today }
        quickCapture = true
        isPinned = true
        if presentation != .expanded { setPresentation(.expanded, animation: animOpen) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.32) { [weak self] in
            guard let self, self.presentation == .expanded, self.editingField == nil else { return }
            self.beginEditing(.add)
        }
    }

    // MARK: Focus timer

    func startFocus(seconds: TimeInterval = 25 * 60) {
        guard timer.phase == .idle else { return }
        timer.start(seconds: seconds, attachedTaskID: activeTask?.id, isBreak: false)
        isPinned = false
    }

    func pauseFocus() { timer.pause() }
    func resumeFocus() { timer.resume() }

    func stopFocus() {
        timer.stop()
        transientWork?.cancel(); transientWork = nil
        transientText = nil; transientSubtitle = nil
        isPinned = false
        setPresentation(basePresentation, animation: animClose)
    }

    private func timerDidFinish() {
        dbg("timerDidFinish")
        let wasBreak = timer.lastFinishedWasBreak
        transientWork?.cancel()
        isPinned = true
        if presentation == .expanded {
            // Already open (e.g. the timer ran while the page was visible): animate the shorter card too.
            withAnimation(animOpen) { applyTransientCopy(wasBreak: wasBreak) }
        } else {
            applyTransientCopy(wasBreak: wasBreak)
            setPresentation(.expanded, animation: animOpen)
        }
        let work = DispatchWorkItem { [weak self] in self?.dismissTransient() }
        transientWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 8.0, execute: work)
    }

    private func applyTransientCopy(wasBreak: Bool) {
        transientText = wasBreak ? "Break complete" : "Focus complete"
        if wasBreak {
            transientSubtitle = "Ready for another round?"
        } else if let next = activeTask?.text {
            transientSubtitle = "Next: \(next)"
        } else {
            transientSubtitle = "Take a moment before the next thing."
        }
    }

    func dismissTransient() {
        transientWork?.cancel(); transientWork = nil
        transientText = nil
        transientSubtitle = nil
        isPinned = false
        setPresentation(basePresentation, animation: animClose)
    }

    func startBreak() {
        transientWork?.cancel(); transientWork = nil
        transientText = nil; transientSubtitle = nil
        isPinned = false
        timer.start(seconds: 5 * 60, attachedTaskID: nil, isBreak: true)
        setPresentation(.compact, animation: animClose)
    }

    private func cancelTransient() {
        transientWork?.cancel(); transientWork = nil
        transientText = nil
        transientSubtitle = nil
    }

    // MARK: Document / file actions

    func openDocumentInDefaultApp() {
        if let url = document.fileURL { NSWorkspace.shared.open(url) }
    }

    func revealDocumentInFinder() {
        if let url = document.fileURL {
            NSWorkspace.shared.activateFileViewerSelecting([url])
        }
    }

    func updateMetrics(_ m: NotchMetrics) {
        var t = Transaction()
        t.disablesAnimations = true
        withTransaction(t) { metrics = m }
    }
}
