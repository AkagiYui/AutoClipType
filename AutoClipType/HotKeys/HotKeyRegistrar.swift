import Carbon
import Foundation

final class HotKeyRegistrar {
    private static var nextID: UInt32 = 0
    private(set) var registeredID: EventHotKeyID?
    private var hotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?
    private var onTrigger: (() -> Void)?

    func register(_ hotKey: HotKey, onTrigger: @escaping () -> Void) {
        guard hotKey.isValid else {
            unregister()
            return
        }
        _ = register(keyCode: hotKey.keyCode, modifiers: hotKey.carbonModifiers, onTrigger: onTrigger)
    }

    // Plain Esc is only valid for temporary cancellation, never as a typing trigger.
    func registerEscape(onTrigger: @escaping () -> Void) -> Bool {
        register(keyCode: UInt32(kVK_Escape), modifiers: 0, onTrigger: onTrigger)
    }

    private func register(keyCode: UInt32, modifiers: UInt32, onTrigger: @escaping () -> Void) -> Bool {
        unregister()
        Self.nextID &+= 1
        let hotKeyID = EventHotKeyID(signature: OSType(0x43545950), id: Self.nextID)
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let selfPointer = Unmanaged.passUnretained(self).toOpaque()

        let installStatus = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, userData in
                guard let event, let userData else { return OSStatus(eventNotHandledErr) }
                let registrar = Unmanaged<HotKeyRegistrar>.fromOpaque(userData).takeUnretainedValue()
                return registrar.handle(event)
            },
            1,
            &eventType,
            selfPointer,
            &eventHandlerRef
        )
        guard installStatus == noErr else {
            NSLog("Failed to install hotkey handler: \(installStatus)")
            return false
        }

        let registerStatus = RegisterEventHotKey(
            keyCode, modifiers, hotKeyID, GetApplicationEventTarget(), 0, &hotKeyRef
        )
        guard registerStatus == noErr else {
            NSLog("Failed to register hotkey: \(registerStatus)")
            unregister()
            return false
        }
        self.onTrigger = onTrigger
        registeredID = hotKeyID
        return true
    }

    // All Carbon hotkeys share the application event target. Let other handlers
    // receive their own events and ignore queued presses from older registrations.
    private func handle(_ event: EventRef) -> OSStatus {
        var id = EventHotKeyID()
        let status = GetEventParameter(
            event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
            nil, MemoryLayout<EventHotKeyID>.size, nil, &id
        )
        guard status == noErr, let registeredID,
              id.signature == registeredID.signature, id.id == registeredID.id else {
            return OSStatus(eventNotHandledErr)
        }
        onTrigger?()
        return noErr
    }

    func unregister() {
        if let hotKeyRef {
            let status = UnregisterEventHotKey(hotKeyRef)
            if status != noErr {
                NSLog("Failed to unregister hotkey: \(status)")
            }
            self.hotKeyRef = nil
        }
        if let eventHandlerRef {
            let status = RemoveEventHandler(eventHandlerRef)
            if status != noErr {
                NSLog("Failed to remove hotkey handler: \(status)")
            }
            self.eventHandlerRef = nil
        }
        registeredID = nil
        onTrigger = nil
    }

    deinit {
        unregister()
    }
}
