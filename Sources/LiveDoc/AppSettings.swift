import Foundation
import Combine
import ServiceManagement

/// User preferences that live outside the Markdown document itself.
final class AppSettings: ObservableObject {
    static let hotKeyDefaultsKey = "livedoc.hotKeyChoice"
    static let lockScreenMusicKey = "livedoc.lockScreenMusic"

    @Published var hotKeyChoice: HotKeyChoice {
        didSet {
            guard oldValue != hotKeyChoice else { return }
            UserDefaults.standard.set(hotKeyChoice.rawValue, forKey: Self.hotKeyDefaultsKey)
            NotificationCenter.default.post(name: .liveDocHotKeyChanged, object: self)
        }
    }

    @Published var lockScreenMusic: Bool {
        didSet {
            guard oldValue != lockScreenMusic else { return }
            UserDefaults.standard.set(lockScreenMusic, forKey: Self.lockScreenMusicKey)
        }
    }

    @Published private(set) var launchAtLogin = false
    @Published private(set) var loginItemMessage: String?
    @Published private(set) var hotKeyRegistrationFailed = false

    init() {
        let raw = UserDefaults.standard.string(forKey: Self.hotKeyDefaultsKey) ?? ""
        hotKeyChoice = HotKeyChoice(rawValue: raw) ?? .controlOptionSpace
        lockScreenMusic = UserDefaults.standard.bool(forKey: Self.lockScreenMusicKey)
        refreshLoginStatus()
    }

    func refreshLoginStatus() {
        let status = SMAppService.mainApp.status
        launchAtLogin = (status == .enabled)
        if status == .requiresApproval {
            loginItemMessage = "Allow LiveDoc in System Settings › General › Login Items."
        } else if status == .enabled {
            loginItemMessage = nil
        }
    }

    func reportHotKeyRegistration(succeeded: Bool) {
        hotKeyRegistrationFailed = !succeeded
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
            loginItemMessage = nil
        } catch {
            // A local (ad-hoc signed) build can be refused by the system. Keep the switch in
            // sync with reality and surface the reason rather than pretending it worked.
            loginItemMessage = error.localizedDescription
        }
        refreshLoginStatus()
        dbg("login item set \(enabled) -> \(launchAtLogin) \(loginItemMessage ?? "ok")")
    }
}

extension Notification.Name {
    static let liveDocHotKeyChanged = Notification.Name("livedoc.hotKeyChoice.changed")
}
