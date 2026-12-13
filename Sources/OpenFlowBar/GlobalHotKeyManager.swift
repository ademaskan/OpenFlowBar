import Carbon
import Foundation

/// Global hotkey manager backed by Carbon's RegisterEventHotKey (works without Accessibility permissions).
final class GlobalHotKeyManager {
    private var hotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?
    private var callback: (() -> Void)?

    // Default shortcut: Option + Command + A (kVK_ANSI_A = 0x00)
    private let keyCode: UInt32 = UInt32(kVK_ANSI_A)
    private let modifiers: UInt32 = UInt32(cmdKey | optionKey)
    private let signature: OSType = 0x4F464252 // "OFBR"
    private let hotKeyID: UInt32 = 1

    func register(handler: @escaping () -> Void) {
        unregister()
        self.callback = handler

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let userData = Unmanaged.passUnretained(self).toOpaque()
        let installStatus = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, userData -> OSStatus in
                guard let userData, let event else { return noErr }
                var hotKeyID = EventHotKeyID()
                let status = GetEventParameter(
                    event,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )
                if status == noErr {
                    let manager = Unmanaged<GlobalHotKeyManager>.fromOpaque(userData).takeUnretainedValue()
                    if hotKeyID.signature == manager.signature && hotKeyID.id == manager.hotKeyID {
                        DispatchQueue.main.async {
                            manager.callback?()
                        }
                    }
                }
                return noErr
            },
            1,
            &eventType,
            userData,
            &eventHandlerRef
        )

        guard installStatus == noErr else { return }

        let id = EventHotKeyID(signature: signature, id: hotKeyID)
        RegisterEventHotKey(
            keyCode,
            modifiers,
            id,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )
    }

    func unregister() {
        if let ref = hotKeyRef {
            UnregisterEventHotKey(ref)
            hotKeyRef = nil
        }
        if let handler = eventHandlerRef {
            RemoveEventHandler(handler)
            eventHandlerRef = nil
        }
        callback = nil
    }

    deinit {
        unregister()
    }
}
