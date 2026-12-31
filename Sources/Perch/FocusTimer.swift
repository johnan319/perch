import Foundation
import Combine

/// A single, task-bound focus timer that survives sleep and relaunch.
final class FocusTimer: ObservableObject {
    enum Phase: String { case idle, running, paused }

    @Published private(set) var phase: Phase = .idle
    @Published private(set) var remaining: TimeInterval = 0
    @Published private(set) var total: TimeInterval = 25 * 60
    @Published private(set) var attachedTaskID: String?
    @Published private(set) var isBreak = false
    /// Preferred focus-session length in minutes; persisted for the next session.
    @Published var focusMinutes: Int = 25 {
        didSet {
            let clamped = min(Self.maximumFocusMinutes, max(Self.minimumFocusMinutes, focusMinutes))
            if clamped != focusMinutes {
                focusMinutes = clamped
                return
            }
            guard oldValue != focusMinutes else { return }
            defaults.set(focusMinutes, forKey: Self.focusMinutesKey)
        }
    }

    var onFinish: (() -> Void)?

    private var endDate: Date?
    private var ticker: Timer?
    private let defaults: UserDefaults
    /// True when the deadline passed while the app was not running.
    private(set) var expiredWhileClosed = false
    /// Whether the most recently finished session was a break.
    private(set) var lastFinishedWasBreak = false

    static let focusMinutesKey = "perch.focusMinutes"
    static let defaultFocusMinutes = 25
    static let minimumFocusMinutes = 5
    static let maximumFocusMinutes = 180

    private enum Key {
        static let phase = "perch.timer.phase"
        static let endDate = "perch.timer.endDate"
        static let remaining = "perch.timer.remaining"
        static let total = "perch.timer.total"
        static let taskID = "perch.timer.taskID"
        static let isBreak = "perch.timer.isBreak"
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let stored = defaults.integer(forKey: Self.focusMinutesKey)
        if stored > 0 {
            focusMinutes = min(Self.maximumFocusMinutes, max(Self.minimumFocusMinutes, stored))
        }
        restore()
    }
    deinit { ticker?.invalidate() }

    var isRunning: Bool { phase == .running }
    var isPaused: Bool { phase == .paused }
    var isActive: Bool { phase != .idle }

    var displaySeconds: Int { max(0, Int(ceil(remaining))) }

    var focusLengthLabel: String {
        Self.focusLengthLabel(minutes: focusMinutes)
    }

    static func focusLengthLabel(minutes: Int) -> String {
        let seconds = minutes * 60
        let h = seconds / 3600, m = (seconds % 3600) / 60
        return h > 0 ? String(format: "%d:%02d:00", h, m) : String(format: "%02d:00", m)
    }

    /// 25:00 / 1:05:00 style.
    var displayString: String {
        let s = displaySeconds
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%02d:%02d", m, sec)
    }

    var progress: Double {
        guard total > 0 else { return 0 }
        return min(1, max(0, 1 - remaining / total))
    }

    // MARK: Control

    func start(seconds: TimeInterval = 25 * 60, attachedTaskID: String? = nil, isBreak: Bool = false) {
        total = seconds
        remaining = seconds
        self.attachedTaskID = attachedTaskID
        self.isBreak = isBreak
        endDate = Date().addingTimeInterval(seconds)
        phase = .running
        save()
        startTicker()
    }

    func pause() {
        guard phase == .running else { return }
        if let end = endDate { remaining = max(0, end.timeIntervalSinceNow) }
        endDate = nil
        phase = .paused
        ticker?.invalidate(); ticker = nil
        save()
    }

    func resume() {
        guard phase == .paused else { return }
        endDate = Date().addingTimeInterval(remaining)
        phase = .running
        save()
        startTicker()
    }

    func stop() {
        ticker?.invalidate(); ticker = nil
        endDate = nil
        phase = .idle
        remaining = 0
        attachedTaskID = nil
        isBreak = false
        save()
    }

    @objc private func tick() {
        guard phase == .running, let end = endDate else { return }
        let rem = end.timeIntervalSinceNow
        if rem <= 0 { finish(); return }
        // Only publish when the visible second changes: the view never re-renders for sub-second noise.
        let newSec = Int(ceil(rem))
        if newSec != displaySeconds { remaining = rem }
    }

    private func finish() {
        lastFinishedWasBreak = isBreak
        ticker?.invalidate(); ticker = nil
        endDate = nil
        phase = .idle
        remaining = 0
        attachedTaskID = nil
        isBreak = false
        save()
        onFinish?()
    }

    private func startTicker() {
        ticker?.invalidate()
        let t = Timer(timeInterval: 0.25, target: self, selector: #selector(tick), userInfo: nil, repeats: true)
        RunLoop.main.add(t, forMode: .common)
        ticker = t
    }

    // MARK: Persistence

    private func save() {
        defaults.set(phase.rawValue, forKey: Key.phase)
        defaults.set(remaining, forKey: Key.remaining)
        defaults.set(total, forKey: Key.total)
        defaults.set(attachedTaskID, forKey: Key.taskID)
        defaults.set(isBreak, forKey: Key.isBreak)
        if let endDate { defaults.set(endDate, forKey: Key.endDate) }
        else { defaults.removeObject(forKey: Key.endDate) }
    }

    private func restore() {
        guard let raw = defaults.string(forKey: Key.phase), let p = Phase(rawValue: raw), p != .idle else { return }
        total = defaults.double(forKey: Key.total)
        remaining = defaults.double(forKey: Key.remaining)
        attachedTaskID = defaults.string(forKey: Key.taskID)
        isBreak = defaults.bool(forKey: Key.isBreak)

        if p == .running {
            guard let end = defaults.object(forKey: Key.endDate) as? Date else { return }
            if end.timeIntervalSinceNow <= 0 {
                expiredWhileClosed = true
                phase = .idle
                remaining = 0
                attachedTaskID = nil
                isBreak = false
                save()
                return
            }
            endDate = end
            remaining = end.timeIntervalSinceNow
            phase = .running
            startTicker()
        } else {
            phase = .paused
        }
    }
}
