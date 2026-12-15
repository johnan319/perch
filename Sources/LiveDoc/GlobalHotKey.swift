import AppKit
import Carbon.HIToolbox

enum HotKeyChoice: String, CaseIterable, Identifiable {
    case controlOptionSpace
    case optionCommandSpace
    case controlCommandSpace

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .controlOptionSpace: return "⌃⌥Space"
        case .optionCommandSpace: return "⌥⌘Space"
        case .controlCommandSpace: return "⌃⌘Space"
        }
    }

    var keyCode: UInt32 { UInt32(kVK_Space) }

    var carbonModifiers: UInt32 {
        switch self {
        case .controlOptionSpace: return UInt32(controlKey | optionKey)
        case .optionCommandSpace: return UInt32(optionKey | cmdKey)
        case .controlCommandSpace: return UInt32(controlKey | cmdKey)
        }
    }
}

/// A Carbon hotkey works from any app without Accessibility permission.
/// Default: ⌃⌥Space — the only global shortcut in v1.
final class GlobalHotKey {
    var action: (() -> Void)?

    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?
    private let signature: OSType = 0x4C444F43 // 'LDOC'
    private let hotKeyID: UInt32 = 1
    private var registered = false

    @discardableResult
    func register(keyCode: UInt32 = UInt32(kVK_Space), modifiers: UInt32 = UInt32(controlKey | optionKey)) -> Bool {
        guard !registered else { return true }

        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                 eventKind: UInt32(kEventHotKeyPressed))
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        let installStatus = InstallEventHandler(GetApplicationEventTarget(), { _, event, userData -> OSStatus in
            guard let event, let userData else { return noErr }
            let me = Unmanaged<GlobalHotKey>.fromOpaque(userData).takeUnretainedValue()
            var hk = EventHotKeyID()
            let s = GetEventParameter(event,
                                      EventParamName(kEventParamDirectObject),
                                      EventParamType(typeEventHotKeyID),
                                      nil,
                                      MemoryLayout<EventHotKeyID>.size,
                                      nil,
                                      &hk)
            if s == noErr, hk.id == me.hotKeyID {
                DispatchQueue.main.async { me.action?() }
            }
            return noErr
        }, 1, &spec, selfPtr, &handlerRef)
        guard installStatus == noErr else { return false }

        let hkID = EventHotKeyID(signature: signature, id: hotKeyID)
        let status = RegisterEventHotKey(keyCode, modifiers, hkID, GetApplicationEventTarget(), 0, &hotKeyRef)
        registered = (status == noErr)
        if !registered {
            NSLog("LiveDoc: RegisterEventHotKey failed ((status))")
        }
        return registered
    }

    func unregister() {
        if let hotKeyRef { UnregisterEventHotKey(hotKeyRef) }
        hotKeyRef = nil
        if let handlerRef { RemoveEventHandler(handlerRef) }
        handlerRef = nil
        registered = false
    }

    deinit { unregister() }
}
