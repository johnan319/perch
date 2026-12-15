import AppKit
import Combine
import EventKit
import Foundation

struct CalendarEvent: Identifiable, Equatable {
    let id: String
    let title: String
    let start: Date
    let end: Date
    let isAllDay: Bool
    let location: String?
    let calendarName: String
    let url: URL?

    func isHappening(at now: Date) -> Bool {
        start <= now && now < end
    }

    var timeRangeText: String {
        guard !isAllDay else { return "All day" }
        return "\(Self.time(start)) – \(Self.time(end))"
    }

    var dayLineText: String {
        let day = start.formatted(.dateTime.weekday(.wide))
        return isAllDay ? "\(day) · All day" : "\(day) · \(timeRangeText)"
    }

    /// Compact text for the glass chip in the Today header.
    func chipText(at now: Date) -> String {
        if isHappening(at: now) { return "Now" }
        let cal = Calendar.current
        if cal.isDate(start, inSameDayAs: now) { return "Next · \(Self.time(start))" }
        if cal.isDateInTomorrow(start) { return "Tomorrow · \(Self.time(start))" }
        return "\(start.formatted(.dateTime.weekday(.abbreviated))) · \(Self.time(start))"
    }

    func countdownText(at now: Date) -> String {
        if isHappening(at: now) { return "Now" }
        let seconds = max(0, start.timeIntervalSince(now))
        let minutes = Int((seconds / 60).rounded(.up))
        if minutes < 60 { return "in \(max(1, minutes)) min" }
        let hours = minutes / 60
        if hours < 24 {
            let rest = minutes % 60
            return rest > 0 ? "in \(hours) hr \(rest) min" : "in \(hours) hr"
        }
        let days = hours / 24
        return "in \(days) day\(days == 1 ? "" : "s")"
    }

    private static func time(_ date: Date) -> String {
        date.formatted(date: .omitted, time: .shortened)
    }
}

/// Read-only next-event source. It only asks for access when the user chooses to connect it.
final class CalendarModel: ObservableObject {
    @Published private(set) var nextEvent: CalendarEvent?
    @Published private(set) var authorizationStatus: EKAuthorizationStatus
    @Published private(set) var errorMessage: String?

    private let store = EKEventStore()
    private var timer: Timer?
    private var storeObserver: NSObjectProtocol?
    private var previewInjected = false
    private let lookahead: TimeInterval = 24 * 60 * 60

    init() {
        authorizationStatus = EKEventStore.authorizationStatus(for: .event)
        storeObserver = NotificationCenter.default.addObserver(
            forName: .EKEventStoreChanged, object: store, queue: .main
        ) { [weak self] _ in self?.refresh() }
        let t = Timer(timeInterval: 30, repeats: true) { [weak self] _ in self?.refresh() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        if hasAccess { refresh() }
    }

    deinit {
        timer?.invalidate()
        if let storeObserver { NotificationCenter.default.removeObserver(storeObserver) }
    }

    var hasAccess: Bool {
        authorizationStatus == .fullAccess || authorizationStatus == .authorized
    }

    var statusText: String {
        switch authorizationStatus {
        case .fullAccess, .authorized: return nextEvent == nil ? "Connected — no events in the next 24 hours." : "Connected — showing your next event."
        case .notDetermined: return "Not connected."
        case .denied: return "Calendar access is off."
        case .restricted: return "Calendar access is restricted on this Mac."
        case .writeOnly: return "LiveDoc needs full calendar access to read events."
        @unknown default: return "Calendar access is unavailable."
        }
    }

    var actionTitle: String? {
        switch authorizationStatus {
        case .notDetermined, .writeOnly: return "Connect Calendar…"
        case .denied: return "Open Settings…"
        default: return nil
        }
    }

    func performPrimaryAction() {
        switch authorizationStatus {
        case .notDetermined, .writeOnly: requestAccess()
        case .denied: openPrivacySettings()
        default: break
        }
    }

    func requestAccess() {
        guard Thread.isMainThread else {
            DispatchQueue.main.async { [weak self] in self?.requestAccess() }
            return
        }
        dbg("calendar request start status=\(authorizationStatus) active=\(NSApp.isActive) main=\(Thread.isMainThread)")
        store.requestFullAccessToEvents { [weak self] granted, error in
            dbg("calendar request completion granted=\(granted) error=\(error?.localizedDescription ?? "nil") status=\(EKEventStore.authorizationStatus(for: .event))")
            DispatchQueue.main.async {
                guard let self else { return }
                self.authorizationStatus = EKEventStore.authorizationStatus(for: .event)
                self.errorMessage = error?.localizedDescription
                if !granted, error == nil, self.authorizationStatus == .notDetermined {
                    self.errorMessage = "macOS didn’t show the Calendar prompt. Open LiveDoc from Finder (or run `open build/LiveDoc.app`), then try again."
                }
                self.refresh()
            }
        }
    }

    func openPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
            NSWorkspace.shared.open(url)
        }
    }

    func refresh() {
        guard !previewInjected else { return }
        authorizationStatus = EKEventStore.authorizationStatus(for: .event)
        guard hasAccess else {
            nextEvent = nil
            return
        }
        let now = Date()
        let predicate = store.predicateForEvents(withStart: now, end: now.addingTimeInterval(lookahead), calendars: nil)
        let mapped = store.events(matching: predicate).compactMap(Self.event(from:))
        let picked = Self.pickNext(from: mapped, now: now)
        if picked != nextEvent { nextEvent = picked }
    }

    /// Stable selection rule, separated from EventKit so it can be unit-tested.
    static func pickNext(from events: [CalendarEvent], now: Date) -> CalendarEvent? {
        events.filter { $0.end > now }.min { lhs, rhs in
            if lhs.start != rhs.start { return lhs.start < rhs.start }
            return lhs.end < rhs.end
        }
    }

    private static func event(from ekEvent: EKEvent) -> CalendarEvent? {
        let title = ekEvent.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !title.isEmpty, let start = ekEvent.startDate, let end = ekEvent.endDate, end > start else { return nil }
        let location = ekEvent.location?.trimmingCharacters(in: .whitespacesAndNewlines)
        return CalendarEvent(id: ekEvent.eventIdentifier ?? "\(start.timeIntervalSince1970)-\(title)",
                             title: title, start: start, end: end, isAllDay: ekEvent.isAllDay,
                             location: location?.isEmpty == false ? location : nil,
                             calendarName: ekEvent.calendar?.title ?? "Calendar",
                             url: ekEvent.url)
    }

    /// Screenshot/debug seam for the `LIVEDOC_FAKE_CALENDAR` environment variable.
    func debugInjectPreviewEvent(now: Date = Date()) {
        previewInjected = true
        nextEvent = CalendarEvent(id: "preview-event", title: "Design review",
                                  start: now.addingTimeInterval(25 * 60),
                                  end: now.addingTimeInterval(55 * 60), isAllDay: false,
                                  location: "Studio 2", calendarName: "Work", url: nil)
    }
}
