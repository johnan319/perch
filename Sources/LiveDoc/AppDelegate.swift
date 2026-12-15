import AppKit
import SwiftUI
import UniformTypeIdentifiers

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var model: AppModel!
    private var island: IslandController!
    private var statusItem: NSStatusItem!
    private var hotKey: GlobalHotKey!
    private var headerItem: NSMenuItem?
    private var detailItem: NSMenuItem?

    // MARK: Lifecycle

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        installMainMenu()

        let metrics = NotchMetrics.current()
        model = AppModel(metrics: metrics)
        island = IslandController(model: model)
        island.start()

        setupStatusItem()
        hotKey = GlobalHotKey()
        hotKey.action = { [weak self] in self?.quickCapture() }
        hotKey.register()

        applyDebugState()
    }

    func applicationDidBecomeActive(_ notification: Notification) { dbg("applicationDidBecomeActive") }
    func applicationDidResignActive(_ notification: Notification) { dbg("applicationDidResignActive") }

    func applicationWillTerminate(_ notification: Notification) {
        hotKey?.unregister()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    // MARK: Main menu (needed for ⌘C/⌘V/⌘A inside the panel's text fields)

    private func installMainMenu() {
        let main = NSMenu()

        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Quit LiveDoc", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        main.addItem(appItem)

        let editItem = NSMenuItem()
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: NSSelectorFromString("undo:"), keyEquivalent: "z")
        let redo = edit.addItem(withTitle: "Redo", action: NSSelectorFromString("redo:"), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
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
            let image = NSImage(systemSymbolName: "checklist", accessibilityDescription: "LiveDoc")
            image?.isTemplate = true
            button.image = image
            button.toolTip = "LiveDoc"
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
        add(menu, "Open LiveDoc", #selector(openIsland))
        add(menu, "Quick capture   ⌃⌥Space", #selector(quickCaptureFromMenu))
        menu.addItem(NSMenuItem.separator())
        add(menu, "Choose document…", #selector(chooseDocument))
        add(menu, "Create demo document", #selector(createDemoDocument))
        menu.addItem(NSMenuItem.separator())
        add(menu, "Open document", #selector(openDocument))
        add(menu, "Reveal in Finder", #selector(revealDocument))
        menu.addItem(NSMenuItem.separator())
        add(menu, "Quit LiveDoc", #selector(quit))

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
        headerItem?.title = "\(model.document.title)  ·  \(model.doneCount) of \(model.totalCount)"
        if model.timer.phase == .idle {
            detailItem?.title = model.document.fileURL?.path ?? ""
        } else {
            detailItem?.title = "\(model.timer.isBreak ? "Break" : "Focus") · \(model.timer.displayString)"
        }
    }

    // MARK: Actions

    @objc private func openIsland() {
        model.expand(pinned: true)
    }

    private func quickCapture() {
        model.quickCaptureNow()
    }

    @objc private func quickCaptureFromMenu() {
        // Let the menu close first.
        DispatchQueue.main.async { [weak self] in self?.quickCapture() }
    }

    @objc private func chooseDocument() {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.title = "Choose a Markdown document"
        panel.message = "LiveDoc reads and writes this file. Use a Markdown checklist ( - [ ] task )."
        panel.allowedContentTypes = [.plainText, .text]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canCreateDirectories = true
        let result = panel.runModal()
        if result == .OK, let url = panel.url {
            model.document.openDocument(url)
        }
        NSApp.deactivate()
    }

    @objc private func createDemoDocument() {
        model.document.createDemoDocument(force: true)
    }

    @objc private func openDocument() { model.openDocumentInDefaultApp() }
    @objc private func revealDocument() { model.revealDocumentInFinder() }
    @objc private func quit() { NSApp.terminate(nil) }

    // MARK: Debug states (for screenshot / motion checks)

    private func applyDebugState() {
        guard let state = ProcessInfo.processInfo.environment["LIVEDOC_STATE"] else { dbg("no LIVEDOC_STATE"); return }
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
                let secs = Double(ProcessInfo.processInfo.environment["LIVEDOC_FOCUS_SECONDS"] ?? "4") ?? 4
                self.model.startFocus(seconds: secs)
            default:
                break
            }
        }
    }
}
