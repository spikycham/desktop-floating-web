//
//  HotKeyManager.swift
//  ai
//

import AppKit
import Carbon.HIToolbox

final class HotKeyManager {
    static let shared = HotKeyManager()

    static let signature: OSType = 0x4149_4B59 // 'AIKY'

    struct Combo {
        let keyCode: UInt32
        let modifiers: UInt32
        let name: String
    }

    static let space = UInt32(kVK_Space)

    static let primaryCombo = Combo(keyCode: space, modifiers: UInt32(optionKey), name: "Option+Space")

    private var hotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?
    private(set) var activeCombo: Combo?

    // Called on the main thread when the hot key fires.
    var onTrigger: (() -> Void)?

    private init() {}

    // Registers the single global shortcut (Option+Space).
    // Returns `false` when another app/system shortcut already owns it.
    @discardableResult
    func register(_ combo: Combo = primaryCombo) -> Bool {
        unregister()

        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let handlerStatus = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, _ in
                guard let event else { return OSStatus(eventNotHandledErr) }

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
                guard status == noErr, hotKeyID.signature == HotKeyManager.signature else {
                    return OSStatus(eventNotHandledErr)
                }

                DispatchQueue.main.async {
                    HotKeyManager.shared.onTrigger?()
                }
                return noErr
            },
            1,
            &eventType,
            nil,
            &eventHandlerRef
        )

        guard handlerStatus == noErr else {
            return false
        }

        let hotKeyID = EventHotKeyID(signature: HotKeyManager.signature, id: 1)
        let registerStatus = RegisterEventHotKey(
            combo.keyCode,
            combo.modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )

        guard registerStatus == noErr else {
            unregister()
            return false
        }

        activeCombo = combo
        return true
    }

    func unregister() {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }
        if let eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
            self.eventHandlerRef = nil
        }
        activeCombo = nil
    }
}
