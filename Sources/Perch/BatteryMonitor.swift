import AppKit
import Foundation
import IOKit.ps

struct BatterySnapshot: Equatable {
    let level: Int
    let isPluggedIn: Bool
    let isCharging: Bool
    let timeToEmpty: Int?
    let timeToFull: Int?
}

/// Copy for the short power-source transient. Kept separate from the view so it can be unit-tested.
struct BatteryNotice: Equatable {
    let snapshot: BatterySnapshot

    var title: String {
        if snapshot.isPluggedIn {
            return snapshot.isCharging ? "Charging" : "Power connected"
        }
        return "On battery"
    }

    var subtitle: String {
        if snapshot.isPluggedIn {
            if snapshot.isCharging, let minutes = snapshot.timeToFull, minutes > 0 {
                return "\(snapshot.level)% · \(Self.duration(minutes)) to full"
            }
            return "\(snapshot.level)% · plugged in"
        }
        if let minutes = snapshot.timeToEmpty, minutes > 0 {
            return "\(snapshot.level)% · \(Self.duration(minutes)) remaining"
        }
        return "\(snapshot.level)% · unplugged"
    }

    var symbolName: String {
        if snapshot.isCharging { return "battery.100.bolt" }
        switch snapshot.level {
        case ..<25: return "battery.25"
        case ..<50: return "battery.50"
        case ..<75: return "battery.75"
        default: return "battery.100"
        }
    }

    private static func duration(_ minutes: Int) -> String {
        let hours = minutes / 60
        let mins = minutes % 60
        if hours > 0 {
            return mins > 0 ? "\(hours) hr \(mins) min" : "\(hours) hr"
        }
        return "\(mins) min"
    }
}

enum TransientKind: Equatable {
    case focusComplete
    case breakComplete
    case battery(BatteryNotice)
    case update(version: String)
}

/// Reads the internal battery through IOKit and fires only on an AC connect/disconnect.
final class BatteryMonitor {
    private(set) var snapshot: BatterySnapshot?
    /// Called on the main queue when the power source changes. The snapshot is the new state.
    var onPowerChange: ((BatterySnapshot) -> Void)?

    private var powerSource: CFRunLoopSource?
    private var wakeObserver: NSObjectProtocol?

    init() {
        snapshot = Self.read()
        // `com.apple.system.powersources.source` is a distributed notification, not a local
        // NotificationCenter one. Use IOKit's run-loop source so plug/unplug transitions are
        // delivered reliably on the main run loop.
        let context = Unmanaged.passUnretained(self).toOpaque()
        if let source = IOPSNotificationCreateRunLoopSource({ rawContext in
            guard let rawContext else { return }
            let monitor = Unmanaged<BatteryMonitor>.fromOpaque(rawContext).takeUnretainedValue()
            DispatchQueue.main.async { monitor.refresh() }
        }, context)?.takeRetainedValue() {
            powerSource = source
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        }
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.refresh() }
    }

    deinit {
        if let powerSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), powerSource, .commonModes)
        }
        if let wakeObserver { NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver) }
    }

    func refresh() {
        guard let next = Self.read() else { return }
        let previous = snapshot
        snapshot = next
        guard let previous, previous.isPluggedIn != next.isPluggedIn else { return }
        onPowerChange?(next)
    }

    static func read() -> BatterySnapshot? {
        let info = IOPSCopyPowerSourcesInfo().takeRetainedValue()
        let sources = IOPSCopyPowerSourcesList(info).takeRetainedValue() as! [CFTypeRef]
        for source in sources {
            let desc = IOPSGetPowerSourceDescription(info, source).takeUnretainedValue() as NSDictionary
            guard let type = desc[kIOPSTypeKey] as? String, type == kIOPSInternalBatteryType else { continue }
            func number(_ key: String) -> Int? { (desc[key] as? NSNumber)?.intValue }
            let current = number(kIOPSCurrentCapacityKey) ?? 0
            let maxCapacity = number(kIOPSMaxCapacityKey) ?? 100
            let level = maxCapacity > 0 ? Int((Double(current) / Double(maxCapacity) * 100).rounded()) : 0
            let isPlugged = (desc[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue
            let charging = (desc[kIOPSIsChargingKey] as? NSNumber)?.boolValue ?? false
            let toEmpty = number(kIOPSTimeToEmptyKey)
            let toFull = number(kIOPSTimeToFullChargeKey)
            return BatterySnapshot(level: min(100, max(0, level)),
                                   isPluggedIn: isPlugged,
                                   isCharging: charging,
                                   timeToEmpty: toEmpty.flatMap { $0 > 0 ? $0 : nil },
                                   timeToFull: toFull.flatMap { $0 > 0 ? $0 : nil })
        }
        return nil
    }
}
