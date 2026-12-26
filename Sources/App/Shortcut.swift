import Carbon

/// A key with the keys held down for it, as Carbon counts them.
struct Shortcut: Codable, Equatable {
    var code: Int, held: Int
    static let usual = Shortcut(code: kVK_ANSI_T, held: optionKey)

    /// Such as ⌥T, with the letter that the keyboard in use shows there.
    var name: String { "\(held & controlKey != 0 ? "⌃" : "")\(held & optionKey != 0 ? "⌥" : "")\(held & shiftKey != 0 ? "⇧" : "")\(held & cmdKey != 0 ? "⌘" : "")\(Letters.name(code))" }

    /// Without ⌃, ⌥ or ⌘ only a function key makes sense, as every other key is for typing.
    var isUsable: Bool { 0...127 ~= code && held & ~(cmdKey | shiftKey | optionKey | controlKey) == 0 && (held & ~shiftKey != 0 || Letters.functions.contains(code)) }

    /// The character it would type if Tuck didn't take it.
    var types: String? {
        guard held & (cmdKey | controlKey) == 0, let text = Letters.typed(code, held: held), !text.isEmpty, text.unicodeScalars.allSatisfy({ $0.value > 32 }) else { return nil }
        return text
    }

    /// Whether macOS or another app keeps it for itself. An app that only listens to it can't be noticed.
    var isTaken: Bool {
        let fn = code >= kVK_F5 ? Int(kEventKeyModifierFnMask) : 0 // macOS counts fn as held for the arrows and F keys.
        var list: Unmanaged<CFArray>?
        if CopySymbolicHotKeys(&list) == noErr, let keys = list?.takeRetainedValue() as? [[String: Any]],
           keys.contains(where: { $0[kHISymbolicHotKeyEnabled] as? Bool == true && $0[kHISymbolicHotKeyCode] as? Int == code && ($0[kHISymbolicHotKeyModifiers] as? Int).map { $0 & ~fn } == held }) { return true }
        var key: EventHotKeyRef?
        let answer = RegisterEventHotKey(UInt32(code), UInt32(held), EventHotKeyID(), GetApplicationEventTarget(), OptionBits(kEventHotKeyExclusive), &key)
        if let key { UnregisterEventHotKey(key) }
        return answer != noErr
    }
}

/// What the keys of the keyboard in use show. Their place decides which key is which, their letter is only for reading.
enum Letters {
    static func on(_ key: Key) -> String { printed(key.code) ?? key.name }

    /// A keyboard prints the large letter, which only the layout knows: in Turkish i and ı have two. It prints a digit also where that needs ⇧, as in French.
    private static func printed(_ code: Int) -> String? {
        guard let plain = typed(code, held: 0), let shifted = typed(code, held: shiftKey), !plain.isEmpty else { return nil }
        return shifted.first?.isUppercase == true || shifted.first?.isNumber == true && plain.first?.isNumber != true ? shifted : plain.uppercased()
    }

    static let functions = [kVK_F1, kVK_F2, kVK_F3, kVK_F4, kVK_F5, kVK_F6, kVK_F7, kVK_F8, kVK_F9, kVK_F10, kVK_F11, kVK_F12, kVK_F13, kVK_F14, kVK_F15, kVK_F16, kVK_F17, kVK_F18, kVK_F19, kVK_F20]

    static func name(_ code: Int) -> String {
        let others = [kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦", kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓"]
        if let number = functions.firstIndex(of: code) { return "F\(number + 1)" }
        if let name = others[code] { return name }
        return printed(code) ?? Key(code: code)?.name ?? "key \(code)"
    }

    /// The layout in use, or the last one with Latin letters when that has none.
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

/// The shortcut that opens Tuck, and for the moment until the panel listens itself, the keys a quick hand presses next.
enum Hotkeys {
    enum Press { case open, key(code: Int, shift: Bool) }
    static var pressed: (Press) -> Void = { _ in }
    private static var opener: EventHotKeyRef?, caught: [EventHotKeyRef] = [], ready = false
    private static let mine = OSType(0x5475636b) // "Tuck"

    static func listen(to shortcut: Shortcut?) {
        if let opener { UnregisterEventHotKey(opener) }
        opener = shortcut.flatMap { register($0.code, $0.held, id: 0) }
    }

    /// Return, Esc and the arrows are caught too, so that nothing meant for Tuck reaches the app in front.
    static func `catch`(after shortcut: Shortcut) {
        guard caught.isEmpty else { return }
        // A hundred keys take macOS 10 to 30 ms, so the likely ones come first.
        for held in shortcut.held & shiftKey != 0 ? [shortcut.held, 0, shiftKey] : [shortcut.held, 0, shiftKey, shortcut.held | shiftKey] {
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
