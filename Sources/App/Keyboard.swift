import Carbon

extension Shortcut {
    /// An app that only listens to it can't be noticed.
    var isTaken: Bool {
        let fn = code >= kVK_F5 || Letters.functions.contains(code) ? Int(kEventKeyModifierFnMask) : 0 // macOS counts fn as held for the arrows and F keys.
        var list: Unmanaged<CFArray>?
        if CopySymbolicHotKeys(&list) == noErr, let keys = list?.takeRetainedValue() as? [[String: Any]],
           keys.contains(where: { $0[kHISymbolicHotKeyEnabled] as? Bool == true && $0[kHISymbolicHotKeyCode] as? Int == code && ($0[kHISymbolicHotKeyModifiers] as? Int).map { $0 & ~fn } == held }) { return true }
        var key: EventHotKeyRef?
        let answer = RegisterEventHotKey(UInt32(code), UInt32(held), EventHotKeyID(), GetApplicationEventTarget(), OptionBits(kEventHotKeyExclusive), &key)
        if let key { UnregisterEventHotKey(key) }
        return answer != noErr
    }
}

/// What the keyboard types, by the place of a key.
enum Keyboard {
    private static var source: TISInputSource? {
        guard let test = Place.variable("TUCK_LAYOUT") else { return TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue() }
        return (TISCreateInputSourceList([kTISPropertyInputSourceID: test] as CFDictionary, true)?.takeRetainedValue() as? [TISInputSource])?.first
    }

    static func typed(_ code: Int, held: Int) -> String? {
        guard let source, let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue()
        var dead: UInt32 = 0, length = 0, characters = [UniChar](repeating: 0, count: 4)
        let answer = CFDataGetBytePtr(data).withMemoryRebound(to: UCKeyboardLayout.self, capacity: 1) {
            UCKeyTranslate($0, UInt16(code), UInt16(kUCKeyActionDown), UInt32(held >> 8 & 0xff), UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysBit), &dead, 4, &length, &characters)
        }
        return answer == noErr ? String(decoding: characters[..<length], as: UTF16.self) : nil
    }
}

enum Hotkeys {
    enum Press { case open, key(code: Int, shift: Bool) }
    static var pressed: (Press) -> Void = { _ in }
    private static var opener: EventHotKeyRef?, caught: [EventHotKeyRef] = [], ready = false
    private static let mine = OSType(0x5475636b)

    static func listen(to shortcut: Shortcut?) {
        if let opener { UnregisterEventHotKey(opener) }
        opener = shortcut.flatMap { register($0.code, $0.held, id: 0) }
    }

    static func `catch`(after shortcut: Shortcut) {
        guard caught.isEmpty else { return }
        // A hidden copy, in a test, leaves the plain keys to the person who is typing meanwhile.
        for held in Place.isHidden ? [shortcut.held] : shortcut.held & shiftKey != 0 ? [shortcut.held, 0, shiftKey] : [shortcut.held, 0, shiftKey, shortcut.held | shiftKey] {
            // A hundred keys take macOS 10 to 30 ms, so the likely ones come first.
            for code in Key.codes + [kVK_Return, kVK_Escape, kVK_LeftArrow, kVK_RightArrow, kVK_UpArrow, kVK_DownArrow] where Shortcut(code: code, held: held) != shortcut {
                if let key = register(code, held, id: UInt32(1 + code * 2 + (held & shiftKey != 0 && shortcut.held & shiftKey == 0 ? 1 : 0))) { caught.append(key) }
            }
        }
    }

    static func release() {
        caught.forEach { UnregisterEventHotKey($0) }
        caught = []
    }

    private static func register(_ code: Int, _ held: Int, id: UInt32) -> EventHotKeyRef? {
        if !ready {
            ready = true
            var kind = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
                var id = EventHotKeyID()
                GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
                Hotkeys.pressed(id.id == 0 ? .open : .key(code: Int(id.id - 1) / 2, shift: (id.id - 1) % 2 == 1))
                return noErr
            }, 1, &kind, nil, nil)
        }
        var key: EventHotKeyRef?
        RegisterEventHotKey(UInt32(code), UInt32(held), EventHotKeyID(signature: mine, id: id), GetApplicationEventTarget(), 0, &key)
        return key
    }
}
