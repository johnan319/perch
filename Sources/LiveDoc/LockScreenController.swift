import AppKit
import Combine
import CoreGraphics
import SwiftUI

/// A dedicated overlay (not the notch panel) that appears above the macOS Lock Screen while
/// music is active. The lock screen is system-owned; putting a window there needs a private
/// SkyLight space, so this feature is opt-in and degrades to a plain high-level window if the
/// private calls are unavailable.
final class LockScreenController {
    private let model: AppModel
    private let settings: AppSettings
    private var panel: LockScreenPanel?
    private var hostingView: NSHostingView<LockScreenNowPlayingView>?
    private var cancellables = Set<AnyCancellable>()
    private var observers: [NSObjectProtocol] = []
    private var screenObserver: NSObjectProtocol?
    private(set) var isLocked = false
    private var skyLightAttempted = false

    private let panelSize = NSSize(width: 500, height: 136)

    init(model: AppModel, settings: AppSettings) {
        self.model = model
        self.settings = settings
    }

    deinit {
        let dnc = DistributedNotificationCenter.default()
        observers.forEach { dnc.removeObserver($0) }
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
    }

    func start() {
        let dnc = DistributedNotificationCenter.default()
        let lockedName = Notification.Name("com.apple.screenIsLocked")
        let unlockedName = Notification.Name("com.apple.screenIsUnlocked")
        observers.append(dnc.addObserver(forName: lockedName, object: nil, queue: .main) { [weak self] _ in
            self?.setLocked(true)
        })
        observers.append(dnc.addObserver(forName: unlockedName, object: nil, queue: .main) { [weak self] _ in
            self?.setLocked(false)
        })

        settings.$lockScreenMusic
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.reconcile() }
            .store(in: &cancellables)

        model.media.$nowPlaying
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.reconcile() }
            .store(in: &cancellables)

        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.positionPanel() }

        isLocked = Self.screenIsLocked()
        if isLocked { model.screenIsLocked = true }
        reconcile()
    }

    /// Used by the distributed lock notifications, and by the `LIVEDOC_FAKE_LOCKED` preview seam.
    func setLocked(_ locked: Bool) {
        guard isLocked != locked else { return }
        isLocked = locked
        model.screenIsLocked = locked
        dbg("lock screen -> \(locked)")
        if locked {
            // Do not leave the hover panel in an expanded state behind the lock screen.
            if model.presentation == .expanded { model.collapse() }
        } else {
            model.syncBasePresentation()
        }
        reconcile()
    }

    private func reconcile() {
        let shouldShow = isLocked && settings.lockScreenMusic && model.media.nowPlaying != nil
        if shouldShow { show() } else { hide() }
    }

    private func show() {
        if panel == nil { makePanel() }
        positionPanel()
        if !skyLightAttempted {
            skyLightAttempted = true
            if let result = LockScreenSky.add(window: panel!) {
                dbg("lock screen SkyLight add result -> \(result)")
            } else {
                dbg("lock screen SkyLight unavailable")
            }
        }
        panel?.orderFrontRegardless()
        dbg("lock screen overlay shown")
    }

    private func hide() {
        panel?.orderOut(nil)
    }

    private func makePanel() {
        let p = LockScreenPanel(contentRect: NSRect(origin: .zero, size: panelSize))
        let hosting = NSHostingView(rootView: LockScreenNowPlayingView(model: model))
        hosting.frame = NSRect(origin: .zero, size: panelSize)
        hosting.autoresizingMask = [.width, .height]
        hosting.wantsLayer = true
        hosting.layer?.backgroundColor = NSColor.clear.cgColor
        p.contentView = hosting
        panel = p
        hostingView = hosting
    }

    private func positionPanel() {
        guard let panel else { return }
        let screen = NSScreen.main ?? NSScreen.screens.first
        guard let screen else { return }
        let size = panelSize
        let x = screen.frame.midX - size.width / 2
        // Bottom-centred, safely below the Lock Screen clock / avatar area.
        let y = screen.frame.minY + 150
        panel.setFrame(NSRect(x: x, y: y, width: size.width, height: size.height), display: true)
    }

    /// Reads the de-facto screen-lock key from the graphics session dictionary. The key is
    /// present only while the screen is actually locked.
    static func screenIsLocked() -> Bool {
        guard let dict = CGSessionCopyCurrentDictionary() as? [String: Any] else { return false }
        if let b = dict["CGSSessionScreenIsLocked"] as? Bool { return b }
        if let n = dict["CGSSessionScreenIsLocked"] as? NSNumber { return n.boolValue }
        return false
    }

    /// Screenshot seam for `LIVEDOC_FAKE_LOCKED=1`; does not change the real session lock state.
    func debugSetLocked(_ locked: Bool) { setLocked(locked) }
}

final class LockScreenPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    init(contentRect: NSRect) {
        super.init(contentRect: contentRect, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isFloatingPanel = true
        hidesOnDeactivate = false
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        isMovable = false
        isMovableByWindowBackground = false
        // The SkyLight absolute-level space does the real lock-screen elevation. This high
        // regular level keeps the preview visible above normal windows too.
        level = NSWindow.Level(rawValue: Int(Int32.max - 2))
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        animationBehavior = .none
        isReleasedWhenClosed = false
        isExcludedFromWindowsMenu = true
        canBecomeVisibleWithoutLogin = true
        title = ""
    }
}

/// Minimal SkyLight bindings (same approach as the MIT SkyLightWindow project): create a
/// high-level space at the Lock Screen notification level and add our panel window to it.
private enum LockScreenSky {
    private typealias MainConn = @convention(c) () -> Int32
    private typealias SpaceCreate = @convention(c) (Int32, Int32, Int32) -> Int32
    private typealias SpaceSetLevel = @convention(c) (Int32, Int32, Int32) -> Int32
    private typealias ShowSpaces = @convention(c) (Int32, CFArray) -> Int32
    private typealias AddWindows = @convention(c) (Int32, Int32, CFArray, Int32) -> Int32

    private static let handle: UnsafeMutableRawPointer? = dlopen(
        "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_NOW
    )
    private static let mainConn: MainConn? = symbol("SLSMainConnectionID")
    private static let spaceCreate: SpaceCreate? = symbol("SLSSpaceCreate")
    private static let spaceSetLevel: SpaceSetLevel? = symbol("SLSSpaceSetAbsoluteLevel")
    private static let showSpaces: ShowSpaces? = symbol("SLSShowSpaces")
    private static let addWindows: AddWindows? = symbol("SLSSpaceAddWindowsAndRemoveFromSpaces")
    private static let connection: Int32? = mainConn?()
    private static let space: Int32? = {
        guard let connection, let create = spaceCreate else { return nil }
        let sid = create(connection, 1, 0)
        guard sid != 0 else { return nil }
        _ = spaceSetLevel?(connection, sid, 400) // kSLSSpaceAbsoluteLevelNotificationCenterAtScreenLock
        _ = showSpaces?(connection, [sid] as CFArray)
        return sid
    }()

    private static func symbol<T>(_ name: String) -> T? {
        guard let handle, let pointer = dlsym(handle, name) else { return nil }
        return unsafeBitCast(pointer, to: T.self)
    }

    /// Returns SkyLight's status code (0 is success in the usual C convention; other values are
    /// logged rather than treated as fatal because the private API is undocumented).
    static func add(window: NSWindow) -> Int32? {
        guard let connection, let space, let add = addWindows else { return nil }
        return add(connection, space, [window.windowNumber] as CFArray, 7)
    }
}

// MARK: - Lock Screen music card

struct LockScreenNowPlayingView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        if let info = model.media.nowPlaying {
            LockScreenMusicCard(model: model, info: info)
        }
    }
}

private struct LockScreenMusicCard: View {
    @ObservedObject var model: AppModel
    let info: NowPlaying

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 5) {
                Image(systemName: "music.note")
                    .font(.system(size: 10, weight: .semibold))
                Text("NOW PLAYING")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(0.8)
                Spacer()
                Text(info.sourceName)
                    .font(.system(size: 10.5, weight: .medium))
            }
            .foregroundStyle(Color.secondary)

            HStack(spacing: 12) {
                artwork
                VStack(alignment: .leading, spacing: 2) {
                    Text(info.title)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Color.primary)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.system(size: 12.5))
                        .foregroundStyle(Color.secondary)
                        .lineLimit(1)
                    Spacer(minLength: 3)
                    progress
                }
                Spacer(minLength: 8)
                controls
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .frame(width: 500, height: 136, alignment: .topLeading)
        .background {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Color.black.opacity(0.34)))
        }
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous)
            .stroke(LinearGradient(colors: [Color.white.opacity(0.32), Color.white.opacity(0.08)],
                                   startPoint: .top, endPoint: .bottom), lineWidth: 1))
        .environment(\.colorScheme, .dark)
    }

    private var subtitle: String {
        let parts = [info.artist, info.album].filter { !$0.isEmpty }
        return parts.isEmpty ? info.sourceName : parts.joined(separator: " · ")
    }

    private var artwork: some View {
        Group {
            if let data = info.artworkData, let image = NSImage(data: data) {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fill)
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.08))
                    Image(systemName: "music.note")
                        .font(.system(size: 22, weight: .medium))
                        .foregroundStyle(Color.secondary)
                }
            }
        }
        .frame(width: 66, height: 66)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
            .stroke(Color.white.opacity(0.12), lineWidth: 1))
    }

    private var progress: some View {
        let now = Date()
        let elapsed = info.elapsed(at: now)
        let fraction = info.duration > 0 ? min(1, max(0, elapsed / info.duration)) : 0
        return VStack(spacing: 2) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.16))
                    Capsule().fill(Palette.accent)
                        .frame(width: max(2, geo.size.width * CGFloat(fraction)))
                }
            }
            .frame(height: 2.5)
            HStack {
                Text(Self.time(elapsed))
                Spacer()
                Text(Self.time(info.duration))
            }
            .font(.system(size: 10, weight: .medium))
            .monospacedDigit()
            .foregroundStyle(Color.secondary)
        }
    }

    private var controls: some View {
        HStack(spacing: 8) {
            lockTransport("backward.fill", size: 13, enabled: info.canPrevious) { model.media.previous() }
            lockTransport(info.isPlaying ? "pause.fill" : "play.fill", size: 17) { model.media.togglePlayPause() }
            lockTransport("forward.fill", size: 13, enabled: info.canNext) { model.media.next() }
        }
    }

    private func lockTransport(_ symbol: String, size: CGFloat, enabled: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(enabled ? Color.primary : Color.secondary.opacity(0.35))
                .frame(width: 34, height: 34)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .liveGlassCapsule()
    }

    private static func time(_ t: TimeInterval) -> String {
        let s = max(0, Int(t.rounded()))
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}
