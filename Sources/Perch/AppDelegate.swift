import AppKit
import SwiftUI
import UniformTypeIdentifiers

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSMenuItemValidation {
    private var model: AppModel!
    private var island: IslandController!
    private var lockScreen: LockScreenController!
    private var statusItem: NSStatusItem!
    private var hotKey: GlobalHotKey!
    private let settings = AppSettings()
    private var settingsWindow: CompanionWindowController?
    private var welcomeWindow: CompanionWindowController?
    private var hotKeyObserver: NSObjectProtocol?
    private var headerItem: NSMenuItem?
    private var detailItem: NSMenuItem?
    private var quickCaptureItem: NSMenuItem?
    private var updateItem: NSMenuItem?

    private let onboardingKey = "perch.didOnboard"

    // MARK: Lifecycle

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        installMainMenu()

        let hadSavedDocument = UserDefaults.standard.string(forKey: "perch.documentPath") != nil
        let metrics = NotchMetrics.current()
        model = AppModel(metrics: metrics)
        model.onSettingsRequested = { [weak self] in self?.showSettings() }
        island = IslandController(model: model)
        island.start()
        lockScreen = LockScreenController(model: model, settings: settings)
        lockScreen.start()

        setupStatusItem()
        hotKey = GlobalHotKey()
        hotKey.action = { [weak self] in self?.quickCapture() }
        registerHotKey(settings.hotKeyChoice)
        hotKeyObserver = NotificationCenter.default.addObserver(
            forName: .perchHotKeyChanged, object: nil, queue: .main
        ) { [weak self] _ in self?.hotKeyPreferenceChanged() }

        applyDebugState()

        if shouldShowWelcome(hadSavedDocument: hadSavedDocument) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in self?.showWelcome() }
        } else {
            model.updates.start()
        }
        if ProcessInfo.processInfo.environment["PERCH_SHOW_SETTINGS"] == "1" {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in self?.showSettings() }
        }
        if ProcessInfo.processInfo.environment["PERCH_CONFLICT"] == "1" {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
                self?.model.document.injectDebugConflictNotice()
            }
        }
        if let battery = ProcessInfo.processInfo.environment["PERCH_FAKE_BATTERY"] {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { [weak self] in
                self?.model.debugBatteryPreview(pluggedIn: battery == "plugged")
            }
        }
        if let calendar = ProcessInfo.processInfo.environment["PERCH_FAKE_CALENDAR"], !calendar.isEmpty {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { [weak self] in
                self?.model.calendar.debugInjectPreviewEvent()
                if calendar == "page" {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
                        self?.model.switchPage(.calendar)
                    }
                }
            }
        }
        if ProcessInfo.processInfo.environment["PERCH_FAKE_LOCKED"] == "1" {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { [weak self] in
                self?.lockScreen.debugSetLocked(true)
            }
        }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        dbg("applicationDidBecomeActive")
        if model != nil { model.calendar.refresh() }
    }
    func applicationDidResignActive(_ notification: Notification) { dbg("applicationDidResignActive") }

    func applicationWillTerminate(_ notification: Notification) {
        hotKey?.unregister()
        if let hotKeyObserver { NotificationCenter.default.removeObserver(hotKeyObserver) }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    // MARK: Main menu (needed for ⌘C/⌘V/⌘A inside the panel's text fields)

    private func installMainMenu() {
        let main = NSMenu()

        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Quit Perch", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        main.addItem(appItem)

        let fileItem = NSMenuItem(title: "File", action: nil, keyEquivalent: "")
        let file = NSMenu(title: "File")
        let close = file.addItem(withTitle: "Close Window", action: #selector(closeCompanionWindow(_:)), keyEquivalent: "w")
        close.target = self
        fileItem.submenu = file
        main.addItem(fileItem)

        let editItem = NSMenuItem()
        let edit = NSMenu(title: "Edit")
        let undo = edit.addItem(withTitle: "Undo", action: #selector(undoDocumentEdit(_:)), keyEquivalent: "z")
        undo.target = self
        let redo = edit.addItem(withTitle: "Redo", action: #selector(redoDocumentEdit(_:)), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        redo.target = self
        edit.addItem(NSMenuItem.separator())
        edit.addItem(withTitle: "Cut", action: NSSelectorFromString("cut:"), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: NSSelectorFromString("copy:"), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: NSSelectorFromString("paste:"), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: NSSelectorFromString("selectAll:"), keyEquivalent: "a")
        editItem.submenu = edit
        main.addItem(editItem)

        NSApp.mainMenu = main
    }

    // MARK: Status item

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            let image = NSImage(systemSymbolName: "checklist", accessibilityDescription: "Perch")
            image?.isTemplate = true
            button.image = image
            button.toolTip = "Perch"
        }

        let menu = NSMenu()
        menu.delegate = self

        let header = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        headerItem = header

        let detail = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        detail.isEnabled = false
        menu.addItem(detail)
        detailItem = detail

        menu.addItem(NSMenuItem.separator())
        add(menu, "Open Perch", #selector(openIsland))
        quickCaptureItem = add(menu, "Quick capture", #selector(quickCaptureFromMenu))
        menu.addItem(NSMenuItem.separator())
        add(menu, "Settings…", #selector(settingsFromMenu))
        updateItem = add(menu, "Check for Updates…", #selector(updateFromMenu))
        add(menu, "Choose document…", #selector(chooseDocument))
        add(menu, "Create demo document", #selector(createDemoDocument))
        menu.addItem(NSMenuItem.separator())
        add(menu, "Open document", #selector(openDocument))
        add(menu, "Reveal in Finder", #selector(revealDocument))
        menu.addItem(NSMenuItem.separator())
        add(menu, "Quit Perch", #selector(quit))

        item.menu = menu
        statusItem = item
    }

    @discardableResult
    private func add(_ menu: NSMenu, _ title: String, _ action: Selector) -> NSMenuItem {
        let mi = NSMenuItem(title: title, action: action, keyEquivalent: "")
        mi.target = self
        menu.addItem(mi)
        return mi
    }

    func menuWillOpen(_ menu: NSMenu) {
        guard model != nil else { return }
        quickCaptureItem?.title = "Quick capture   \(settings.hotKeyChoice.displayName)"
        headerItem?.title = "\(model.document.title)  ·  \(model.doneCount) of \(model.totalCount)"
        if model.timer.phase == .idle {
            detailItem?.title = model.document.fileURL?.path ?? ""
        } else {
            detailItem?.title = "\(model.timer.isBreak ? "Break" : "Focus") · \(model.timer.displayString)"
        }
        if model.updates.isInstalling {
            updateItem?.title = "Updating Perch…"
            updateItem?.isEnabled = false
        } else if let version = model.updates.availableRelease?.version {
            updateItem?.title = "Install Update \(version)…"
            updateItem?.isEnabled = true
        } else {
            updateItem?.title = "Check for Updates…"
            updateItem?.isEnabled = true
        }
    }

    // MARK: Actions

    @objc private func openIsland() {
        island.bringToFront()
        model.expand(pinned: true)
    }

    private func quickCapture() {
        island.bringToFront()
        model.quickCaptureNow()
    }

    @objc private func quickCaptureFromMenu() {
        // Let the menu close first.
        DispatchQueue.main.async { [weak self] in self?.quickCapture() }
    }

    @objc private func settingsFromMenu() {
        DispatchQueue.main.async { [weak self] in self?.showSettings() }
    }

    @objc private func updateFromMenu() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.showSettings()
            if self.model.updates.availableRelease != nil {
                self.model.installUpdate()
            } else {
                self.model.updates.check(manual: true)
            }
        }
    }

    @objc private func chooseDocument() { _ = chooseDocumentReturningSuccess() }

    @discardableResult
    private func chooseDocumentReturningSuccess() -> Bool {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.title = "Choose a Markdown document"
        panel.message = "Perch reads and writes this file. Use a Markdown checklist ( - [ ] task )."
        panel.allowedContentTypes = [.plainText, .text]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canCreateDirectories = true
        let result = panel.runModal()
        var chosen = false
        if result == .OK, let url = panel.url {
            model.document.openDocument(url)
            chosen = true
        }
        if let settingsWindow {
            NSApp.activate(ignoringOtherApps: true)
            settingsWindow.window?.makeKeyAndOrderFront(nil)
        } else if let welcomeWindow {
            NSApp.activate(ignoringOtherApps: true)
            welcomeWindow.window?.makeKeyAndOrderFront(nil)
        } else {
            deactivateIfNoCompanionWindows()
        }
        return chosen
    }

    @objc private func createDemoDocument() {
        model.document.createDemoDocument(force: true)
    }

    @objc private func openDocument() { model.openDocumentInDefaultApp() }
    @objc private func revealDocument() { model.revealDocumentInFinder() }
    @objc private func quit() { NSApp.terminate(nil) }

    @objc private func closeCompanionWindow(_ sender: Any?) {
        if let window = settingsWindow?.window, window.isVisible {
            window.performClose(nil)
        } else if let window = welcomeWindow?.window, window.isVisible {
            window.performClose(nil)
        }
    }

    // MARK: Settings, welcome, login item

    private func showSettings() {
        settings.refreshLoginStatus()
        if let settingsWindow {
            NSApp.activate(ignoringOtherApps: true)
            settingsWindow.window?.makeKeyAndOrderFront(nil)
            return
        }
        let view = SettingsView(
            model: model,
            settings: settings,
            updates: model.updates,
            onChooseDocument: { [weak self] in _ = self?.chooseDocumentReturningSuccess() },
            onRevealDocument: { [weak self] in self?.model.revealDocumentInFinder() }
        )
        let controller = CompanionWindowController(
            title: "Perch Settings",
            size: NSSize(width: 460, height: 850),
            content: AnyView(view)
        )
        controller.onClose = { [weak self] in
            self?.settingsWindow = nil
            self?.deactivateIfNoCompanionWindows()
        }
        settingsWindow = controller
        NSApp.activate(ignoringOtherApps: true)
        controller.showWindow(nil)
        controller.window?.makeKeyAndOrderFront(nil)
    }

    private func deactivateIfNoCompanionWindows() {
        guard settingsWindow == nil, welcomeWindow == nil else { return }
        if model.presentation != .expanded { NSApp.deactivate() }
    }

    private func shouldShowWelcome(hadSavedDocument: Bool) -> Bool {
        let env = ProcessInfo.processInfo.environment
        if env["PERCH_FORCE_ONBOARDING"] == "1" { return true }
        if env["PERCH_DATA_DIR"] != nil { return false }
        if UserDefaults.standard.bool(forKey: onboardingKey) { return false }
        return !hadSavedDocument
    }

    private func showWelcome() {
        guard welcomeWindow == nil else { return }
        let view = WelcomeView(
            hotKeyName: settings.hotKeyChoice.displayName,
            onUseDemo: { [weak self] in self?.finishOnboarding() },
            onChooseFile: { [weak self] in
                guard let self else { return }
                if self.chooseDocumentReturningSuccess() { self.finishOnboarding() }
            }
        )
        let controller = CompanionWindowController(
            title: "Welcome to Perch",
            size: NSSize(width: 520, height: 500),
            content: AnyView(view),
            welcomeStyle: true
        )
        controller.onClose = { [weak self] in
            self?.welcomeWindow = nil
            UserDefaults.standard.set(true, forKey: self?.onboardingKey ?? "perch.didOnboard")
            self?.model.updates.start()
            self?.deactivateIfNoCompanionWindows()
        }
        welcomeWindow = controller
        NSApp.activate(ignoringOtherApps: true)
        controller.showWindow(nil)
        controller.window?.makeKeyAndOrderFront(nil)
    }

    private func finishOnboarding() {
        UserDefaults.standard.set(true, forKey: onboardingKey)
        welcomeWindow?.close()
        model.updates.start()
    }

    // MARK: Menu validation and document undo

    @objc private func undoDocumentEdit(_ sender: Any?) {
        if model.editingField != nil {
            if let editor = NSApp.keyWindow?.firstResponder as? NSTextView,
               let manager = editor.undoManager, manager.canUndo {
                manager.undo()
            }
            return
        }
        model.undoDocumentChange()
    }

    @objc private func redoDocumentEdit(_ sender: Any?) {
        if model.editingField != nil {
            if let editor = NSApp.keyWindow?.firstResponder as? NSTextView,
               let manager = editor.undoManager, manager.canRedo {
                manager.redo()
            }
            return
        }
        model.redoDocumentChange()
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        guard model != nil else { return false }
        if menuItem.action == #selector(undoDocumentEdit(_:)) {
            if model.editingField != nil {
                let editor = NSApp.keyWindow?.firstResponder as? NSTextView
                return editor?.undoManager?.canUndo ?? false
            }
            menuItem.title = model.document.undoActionName.map { "Undo \($0)" } ?? "Undo"
            return model.document.canUndo
        }
        if menuItem.action == #selector(redoDocumentEdit(_:)) {
            if model.editingField != nil {
                let editor = NSApp.keyWindow?.firstResponder as? NSTextView
                return editor?.undoManager?.canRedo ?? false
            }
            menuItem.title = model.document.redoActionName.map { "Redo \($0)" } ?? "Redo"
            return model.document.canRedo
        }
        return true
    }

    // MARK: Hotkey

    private func hotKeyPreferenceChanged() {
        registerHotKey(settings.hotKeyChoice)
    }

    private func registerHotKey(_ choice: HotKeyChoice) {
        hotKey.unregister()
        let ok = hotKey.register(keyCode: choice.keyCode, modifiers: choice.carbonModifiers)
        settings.reportHotKeyRegistration(succeeded: ok)
        dbg("hotkey register \(choice.displayName) -> \(ok)")
    }

    // MARK: Debug states (for screenshot / motion checks)

    private func applyDebugState() {
        guard let state = ProcessInfo.processInfo.environment["PERCH_STATE"] else { dbg("no PERCH_STATE"); return }
        dbg("debug state requested: \(state)")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            guard let self else { return }
            dbg("applying debug state: \(state)")
            switch state {
            case "expanded":
                self.model.expand(pinned: true)
            case "compact":
                self.model.presentation = .compact
            case "edit":
                self.model.expand(pinned: true)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
                    self?.model.beginEditing(.add)
                }
            case "autofocus":
                if self.model.timer.phase != .idle { self.model.timer.stop() }
                let secs = Double(ProcessInfo.processInfo.environment["PERCH_FOCUS_SECONDS"] ?? "4") ?? 4
                self.model.startFocus(seconds: secs)
            default:
                break
            }
        }
    }
}
