import AppKit
import Carbon.HIToolbox

/// Registered hot keys: the system wakes us only for these combinations, so ordinary typing is never seen.
final class HotKeys {
    enum Action: UInt32 { case next = 1, previous, sameApp, cancel, left, right, up, down, quitApp, closeWindow, minimize, hideApp }
    var onPress: ((Action) -> Void)?, onRelease: ((Action) -> Void)?
    private var refs: [Action: EventHotKeyRef] = [:]
    private var handler: EventHandlerRef?
    private let signature: OSType = 0x464C_4B54

    init() {
        var specs = [EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
                     EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased))]
        InstallEventHandler(GetEventDispatcherTarget(), { _, event, context in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            let me = Unmanaged<HotKeys>.fromOpaque(context!).takeUnretainedValue()
            guard let action = Action(rawValue: id.id) else { return noErr }
            GetEventKind(event) == UInt32(kEventHotKeyPressed) ? me.onPress?(action) : me.onRelease?(action)
            return noErr
        }, 2, &specs, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    @discardableResult func register(_ action: Action, key: Int, modifiers: Int) -> Bool {
        unregister(action)
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(UInt32(key), UInt32(modifiers), EventHotKeyID(signature: signature, id: action.rawValue), GetEventDispatcherTarget(), 0, &ref)
        if let ref, status == noErr { refs[action] = ref; return true }
        return false
    }

    func unregister(_ action: Action) { if let r = refs.removeValue(forKey: action) { UnregisterEventHotKey(r) } }
}
