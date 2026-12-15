import AppKit
import SwiftUI
import Combine

/// The borderless panel that carries the island. It never activates the owning app.
final class IslandPanel: NSPanel {
    var allowsKey = false

    override var canBecomeKey: Bool { allowsKey }
    override var canBecomeMain: Bool { false }

    init(contentRect: NSRect) {
        super.init(contentRect: contentRect,
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isFloatingPanel = true
        hidesOnDeactivate = false
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        isMovable = false
        isMovableByWindowBackground = false
        level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        // One Space at a time: a horizontal Spaces swipe leaves the island behind instead of
        // dragging it onto every desktop. An explicit open (menu / hotkey) rebuilds the panel
        // on the active Space because a .nonactivatingPanel ignores moveToActiveSpace.
        collectionBehavior = [.managed, .fullScreenAuxiliary, .ignoresCycle]
        animationBehavior = .none
        ignoresMouseEvents = true
        acceptsMouseMovedEvents = true
        becomesKeyOnlyIfNeeded = false
        isReleasedWhenClosed = false
        isExcludedFromWindowsMenu = true
        title = ""
    }
}

/// Owns the panel, the pointer monitors and the small hover state machine.
///
/// The panel is deliberately fixed at its maximum size. Only the SwiftUI shape inside it animates,
/// so there is one clock (SwiftUI's spring) and no window-frame / content desync. When the island
/// is not expanded the window ignores mouse events, so its transparent remainder cannot block the
/// menu bar or other apps. Hover is tracked with global mouse-moved monitors (no Accessibility
/// permission is needed for mouse events).
final class IslandController: NSObject {
    private let model: AppModel
    private var panel: IslandPanel!
    private var hostingView: NSHostingView<IslandView>!

    private var cancellables = Set<AnyCancellable>()
    private var globalMouseMonitor: Any?
    private var localMouseMonitor: Any?
    private var localKeyMonitor: Any?
    private var screenObserver: NSObjectProtocol?

    private var previousApp: NSRunningApplication?
    private var workspaceObserver: NSObjectProtocol?

    init(model: AppModel) {
        self.model = model
        super.init()
    }

    deinit {
        if let m = globalMouseMonitor { NSEvent.removeMonitor(m) }
        if let m = localMouseMonitor { NSEvent.removeMonitor(m) }
        if let m = localKeyMonitor { NSEvent.removeMonitor(m) }
        if let o = screenObserver { NotificationCenter.default.removeObserver(o) }
        if let o = workspaceObserver { NSWorkspace.shared.notificationCenter.removeObserver(o) }
    }

    // MARK: Setup

    func start() {
        makePanel()
        observeModel()
        installMonitors()
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil, queue: .main) { [weak self] _ in self?.screenParametersChanged() }

        workspaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil, queue: .main) { [weak self] note in
                guard let self,
                      let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                      app.processIdentifier != ProcessInfo.processInfo.processIdentifier else { return }
                self.previousApp = app
            }

        if let front = NSWorkspace.shared.frontmostApplication,
           front.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            previousApp = front
        }
        panel.orderFrontRegardless()
        applyPresentation(model.presentation)
        updateKeyPolicy()
    }

    private func makePanel() {
        let m = model.metrics
        panel = IslandPanel(contentRect: m.windowFrame)
        panel.setFrame(m.windowFrame, display: true)
        hostingView = NSHostingView(rootView: IslandView(model: model))
        hostingView.frame = NSRect(origin: .zero, size: m.windowFrame.size)
        hostingView.autoresizingMask = [.width, .height]
        hostingView.wantsLayer = true
        hostingView.layer?.backgroundColor = NSColor.clear.cgColor
        panel.contentView = hostingView
    }

    private func observeModel() {
        model.$presentation
            .sink { [weak self] p in
                self?.applyPresentation(p)
                // @Published fires in willSet: read the model's new values on the next runloop turn.
                DispatchQueue.main.async { self?.updateKeyPolicy() }
            }
            .store(in: &cancellables)

        model.$editingField
            .sink { [weak self] _ in
                DispatchQueue.main.async { self?.updateKeyPolicy() }
            }
            .store(in: &cancellables)
    }

    // MARK: Presentation / hit-testing policy

    private func applyPresentation(_ p: IslandPresentation) {
        guard panel != nil else { return }
        // While collapsed the window must be fully click-through: its transparent area is large.
        panel.ignoresMouseEvents = (p != .expanded)
        if p != .expanded {
            DispatchQueue.main.async { [weak self] in self?.restorePreviousAppIfNeeded() }
        }
    }

    /// Interacting with the island (or focusing its text field) can make this accessory app active.
    /// When the island retracts, hand focus back to whatever app the user was in.
    private func restorePreviousAppIfNeeded() {
        dbg("restore check active=\(NSApp.isActive) prev=\(previousApp?.localizedName ?? "nil")")
        guard NSApp.isActive else { return }
        let prev = previousApp
        if let prev, !prev.isTerminated {
            let ok = prev.activate(options: [.activateAllWindows])
            dbg("previous.activate -> \(ok) active=\(NSApp.isActive)")
        }
        if NSApp.isActive { NSApp.deactivate() }
        previousApp = nil
    }

    private func updateKeyPolicy() {
        let allow = model.presentation == .expanded || model.editingField != nil
        panel.allowsKey = allow
        dbg("keyPolicy allow=\(allow) editing=\(String(describing: model.editingField)) isKey=\(panel.isKeyWindow) appActive=\(NSApp.isActive)")
        if model.editingField != nil, allow, !panel.isKeyWindow {
            // A .nonactivatingPanel can become key without activating the app.
            panel.makeKey()
            dbg("after makeKey isKey=\(panel.isKeyWindow) appActive=\(NSApp.isActive)")
        }
        if !allow && panel.isKeyWindow {
            panel.resignKey()
        }
    }

    // MARK: Monitors

    private func installMonitors() {
        let globalMask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .leftMouseDown, .rightMouseDown]
        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: globalMask) { [weak self] event in
            self?.handleGlobal(event)
        }
        let localMask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .leftMouseDown, .rightMouseDown]
        localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: localMask) { [weak self] event in
            self?.handleLocal(event)
            return event
        }
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            if event.keyCode == 53 { // Escape
                DispatchQueue.main.async { self?.model.escapePressed() }
                return nil
            }
            return event
        }
    }

    private func handleGlobal(_ event: NSEvent) {
        guard !model.screenIsLocked else { return }
        guard panel.isOnActiveSpace else { return }
        switch event.type {
        case .mouseMoved, .leftMouseDragged:
            pointerMoved()
        case .leftMouseDown, .rightMouseDown:
            if model.presentation == .expanded {
                if !model.contains(screenPoint: NSEvent.mouseLocation) { model.collapse() }
            } else if model.contains(screenPoint: NSEvent.mouseLocation) {
                model.expand(pinned: true)
            }
        default:
            break
        }
    }

    private func handleLocal(_ event: NSEvent) {
        switch event.type {
        case .mouseMoved, .leftMouseDragged:
            pointerMoved()
        case .leftMouseDown, .rightMouseDown:
            // Clicking inside a hover-opened island no longer pins it: the pointer leaving still
            // collapses. Pinning is explicit only (click the collapsed notch or use Open LiveDoc).
            break
        default:
            break
        }
    }

    // MARK: Hover state machine

    private func pointerMoved() {
        guard panel != nil else { return }
        guard !model.screenIsLocked else { return }
        guard panel.isOnActiveSpace else { return }
        let inside = model.contains(screenPoint: NSEvent.mouseLocation)
        if inside {
            if model.presentation != .expanded {
                dbg("hover enter -> expand")
                model.expand(pinned: false)
            }
        } else {
            if model.presentation == .expanded,
               !model.isPinned, model.editingField == nil, model.transientText == nil {
                dbg("hover leave -> collapse")
                model.collapse()
            }
        }
    }

    // MARK: Screen changes

    /// Called only by explicit actions (menu Open, quick capture). A plain hover is deliberately
    /// ignored on other Spaces; the action makes the panel land on the active Space first.
    func bringToActiveSpaceIfNeeded() {
        guard panel != nil, !panel.isOnActiveSpace else { return }
        dbg("rebuild panel on active Space")
        panel.orderOut(nil)
        makePanel()
        applyPresentation(model.presentation)
        updateKeyPolicy()
        panel.orderFrontRegardless()
    }

    private func screenParametersChanged() {
        let m = NotchMetrics.current()
        model.updateMetrics(m)
        panel.setFrame(m.windowFrame, display: true)
        hostingView.frame = NSRect(origin: .zero, size: m.windowFrame.size)
        panel.orderFrontRegardless()
    }
}
