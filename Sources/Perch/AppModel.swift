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
    let battery: BatteryMonitor
    let calendar: CalendarModel
    let updates: UpdateController

    @Published var metrics: NotchMetrics
    @Published var presentation: IslandPresentation = .dormant
    @Published var isPinned = false
    @Published var editingField: EditingField?
    @Published var newTaskText = ""
    @Published var draftTaskText = ""
    @Published var transientText: String?
    @Published var transientSubtitle: String?
    @Published var transientKind: TransientKind?
    @Published var page: IslandPage = .today

    /// Set by LockScreenController while the display is locked. Hover/pointer monitors ignore it.
    var screenIsLocked = false

    /// Set by AppDelegate so the view can open its companion Settings window.
    var onSettingsRequested: (() -> Void)?

    private var quickCapture = false
    private var transientWork: DispatchWorkItem?
    private var conflictWork: DispatchWorkItem?
    private var mediaWasPresent = false
    private var lastNotifiedUpdateVersion: String?
    private var cancellables = Set<AnyCancellable>()

    init(metrics: NotchMetrics, documentURL: URL? = nil, defaults: UserDefaults = .standard) {
        self.metrics = metrics
        if let documentURL {
            self.document = DocumentStore(documentURL: documentURL)
        } else {
            self.document = DocumentStore()
        }
        self.timer = FocusTimer(defaults: defaults)
        self.media = NowPlayingSource()
        self.battery = BatteryMonitor()
        self.calendar = CalendarModel()
        self.updates = UpdateController()

        // Forward document changes through the model so every island view observing the model refreshes.
        document.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)

        // A conflict notice is a transient event, not a permanent state.
        document.$conflictNotice
            .receive(on: DispatchQueue.main)
            .sink { [weak self] notice in
                self?.conflictWork?.cancel(); self?.conflictWork = nil
                guard notice != nil else { return }
                let work = DispatchWorkItem { [weak self] in self?.document.dismissConflictNotice() }
                self?.conflictWork = work
                DispatchQueue.main.asyncAfter(deadline: .now() + 6, execute: work)
            }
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

        calendar.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)

        updates.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)
        updates.$phase
            .receive(on: DispatchQueue.main)
            .sink { [weak self] phase in self?.updatePhaseDidChange(phase) }
            .store(in: &cancellables)
        calendar.$nextEvent
            .receive(on: DispatchQueue.main)
            .sink { [weak self] event in
                guard let self, event == nil, self.page == .calendar else { return }
                withAnimation(self.pageAnimation) { self.page = .today }
            }
            .store(in: &cancellables)

        timer.onFinish = { [weak self] in self?.timerDidFinish() }
        battery.onPowerChange = { [weak self] snapshot in self?.powerSourceDidChange(snapshot) }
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
    var hasAvailableUpdate: Bool { updates.availableRelease != nil && !updates.isInstalling }

    private var pageAnimation: Animation { reduceMotion ? Motion.reduced : .easeInOut(duration: 0.18) }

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
        if target == .calendar && calendar.nextEvent == nil { return }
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

    func deleteTask(_ task: DocTask) {
        withAnimation(animTick) { document.deleteTask(id: task.id) }
    }

    // MARK: Undo / redo

    func undoDocumentChange() {
        withAnimation(animTick) { _ = document.undo() }
    }

    func redoDocumentChange() {
        withAnimation(animTick) { _ = document.redo() }
    }

    func openSettings() { onSettingsRequested?() }

    func beginEditing(_ field: EditingField) {
        if field == .add { newTaskText = "" }
        if case .task(let id) = field, let t = document.tasks.first(where: { $0.id == id }) {
            draftTaskText = t.text
        }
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
        } else {
            collapseAfterEditingIfPointerOutside()
        }
    }

    func cancelEditing() {
        editingField = nil
        quickCapture = false
        collapseAfterEditingIfPointerOutside()
    }

    private func collapseAfterEditingIfPointerOutside() {
        guard presentation == .expanded, editingField == nil, !isPinned, !quickCapture else { return }
        guard !contains(screenPoint: NSEvent.mouseLocation) else { return }
        collapse()
    }

    func escapePressed() {
        if editingField != nil {
            cancelEditing()
            return
        }
        if document.conflictNotice != nil {
            document.dismissConflictNotice()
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
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.40) { [weak self] in
            guard let self, self.presentation == .expanded, self.editingField == nil else { return }
            self.beginEditing(.add)
        }
    }

    // MARK: Focus timer

    func startFocus(seconds: TimeInterval? = nil) {
        guard timer.phase == .idle else { return }
        let duration = seconds ?? TimeInterval(timer.focusMinutes * 60)
        timer.start(seconds: duration, attachedTaskID: activeTask?.id, isBreak: false)
        isPinned = false
    }

    func pauseFocus() { timer.pause() }
    func resumeFocus() { timer.resume() }

    func stopFocus() {
        timer.stop()
        transientWork?.cancel(); transientWork = nil
        transientText = nil; transientSubtitle = nil
        transientKind = nil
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
        dbg("timerDidFinish state text=\(transientText ?? "nil") presentation=\(presentation)")
        // A timer completion sets several @Published values before changing the presentation.
        // Nudge SwiftUI once after that batch so the 180-pt completion card is always picked up.
        DispatchQueue.main.async { [weak self] in self?.objectWillChange.send() }
        let work = DispatchWorkItem { [weak self] in self?.dismissTransient() }
        transientWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 8.0, execute: work)
    }

    private func applyTransientCopy(wasBreak: Bool) {
        transientText = wasBreak ? "Break complete" : "Focus complete"
        transientKind = wasBreak ? .breakComplete : .focusComplete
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
        transientKind = nil
        isPinned = false
        setPresentation(basePresentation, animation: animClose)
    }

    // MARK: In-app updates

    private func updatePhaseDidChange(_ phase: UpdatePhase) {
        switch phase {
        case .available(let release):
            guard lastNotifiedUpdateVersion != release.version,
                  editingField == nil, transientText == nil else { return }
            lastNotifiedUpdateVersion = release.version
            presentUpdateNotice(version: release.version)
        case .downloading, .verifying, .installing:
            guard case .update = transientKind else { return }
            transientWork?.cancel(); transientWork = nil
            transientText = "Updating Perch"
            transientSubtitle = updates.statusText
            isPinned = true
            DispatchQueue.main.async { [weak self] in self?.objectWillChange.send() }
        case .failed(let message):
            guard case .update = transientKind else { return }
            transientWork?.cancel(); transientWork = nil
            transientText = "Update failed"
            transientSubtitle = message
            isPinned = true
            DispatchQueue.main.async { [weak self] in self?.objectWillChange.send() }
        case .idle, .checking, .upToDate:
            break
        }
    }

    private func presentUpdateNotice(version: String) {
        transientWork?.cancel(); transientWork = nil
        transientKind = .update(version: version)
        transientText = "Update available"
        transientSubtitle = "Perch \(version) is ready to install."
        isPinned = true
        if presentation != .expanded {
            setPresentation(.expanded, animation: animOpen)
        }
        DispatchQueue.main.async { [weak self] in self?.objectWillChange.send() }
        let work = DispatchWorkItem { [weak self] in
            guard let self, case .update = self.transientKind, !self.updates.isInstalling else { return }
            self.dismissTransient()
        }
        transientWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 12.0, execute: work)
    }

    func installUpdate() {
        if case .update = transientKind {
            transientWork?.cancel(); transientWork = nil
            transientText = "Updating Perch"
            transientSubtitle = updates.statusText
            isPinned = true
        }
        updates.installUpdate()
    }

    func startBreak() {
        transientWork?.cancel(); transientWork = nil
        transientText = nil; transientSubtitle = nil
        transientKind = nil
        isPinned = false
        timer.start(seconds: 5 * 60, attachedTaskID: nil, isBreak: true)
        setPresentation(.compact, animation: animClose)
    }

    private func cancelTransient() {
        transientWork?.cancel(); transientWork = nil
        transientText = nil
        transientSubtitle = nil
        transientKind = nil
    }

    // MARK: Battery transient

    private func powerSourceDidChange(_ snapshot: BatterySnapshot) {
        // Never pull a text field out from under the user, and do not replace a focus-complete
        // message that is already on screen. The monitor keeps the latest state either way.
        guard editingField == nil, transientText == nil else { return }
        let notice = BatteryNotice(snapshot: snapshot)
        transientWork?.cancel(); transientWork = nil
        isPinned = true
        if presentation == .expanded {
            withAnimation(animOpen) { applyBatteryNotice(notice) }
        } else {
            applyBatteryNotice(notice)
            setPresentation(.expanded, animation: animOpen)
        }
        DispatchQueue.main.async { [weak self] in self?.objectWillChange.send() }
        let work = DispatchWorkItem { [weak self] in self?.dismissTransient() }
        transientWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0, execute: work)
    }

    private func applyBatteryNotice(_ notice: BatteryNotice) {
        transientText = notice.title
        transientSubtitle = notice.subtitle
        transientKind = .battery(notice)
    }

    /// Screenshot seam for the `PERCH_FAKE_BATTERY` environment variable.
    func debugBatteryPreview(pluggedIn: Bool) {
        let level = battery.snapshot?.level ?? 72
        let snapshot = BatterySnapshot(level: level,
                                       isPluggedIn: pluggedIn,
                                       isCharging: pluggedIn,
                                       timeToEmpty: pluggedIn ? nil : 69,
                                       timeToFull: pluggedIn ? 42 : nil)
        powerSourceDidChange(snapshot)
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

    func openCalendarApp() {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal") {
            NSWorkspace.shared.open(url)
        }
    }
}
