import AppKit

/// The command line. What only concerns the texts works on the files, with or without the app. What concerns the window is asked of the app.
enum Commands {
    static let help = """
    Tuck keeps twenty texts, one on each key of the left half of the keyboard: 1 to 5, Q to T, A to G, Z to B.

      tuck state                         what is on the keys
      tuck read Q                        one text
      tuck copy Q                        put it on the clipboard
      tuck put Q "a text"                save a text (- reads it from the input)
      tuck delete Q
      tuck move Q W                      two texts trade keys
      tuck undo | redo                   for a day, also after closing
      tuck import                        bring over the first Tuck's texts that aren't here
      tuck start-empty                   when the first Tuck's file can't be read
      tuck settings                      shortcut, pocket, login
      tuck settings shortcut alt+t       | pocket on | login on

    With the app running:
      tuck open | close | window | quit
      tuck press shift+q                 also esc, return, tab, up, cmd+z, …
      tuck type "some words"             into the text box
      tuck click "Change Q"              any name that `tuck window` lists
      tuck drag Q W                      with the pointer
      tuck point Q | hold shift | hold nothing
      tuck screenshot FILE.png
    """

    static func run(_ words: [String]) -> Int32 {
        do {
            let answer = try answer(words)
            print(answer)
            return answer.hasPrefix("{\"ok\":false") ? 1 : 0
        } catch {
            let trouble = error as? Trouble ?? Trouble(code: "error", say: error.localizedDescription)
            print(json(["ok": false, "error": trouble.code, "say": trouble.say]))
            return 1
        }
    }

    private static func answer(_ words: [String]) throws -> String {
        let store = Place.store, more = Array(words.dropFirst())
        func key(_ index: Int) throws -> Key {
            guard more.indices.contains(index), let key = Key(name: more[index]) else { throw Trouble(code: "key", say: "Name a key: 1 to 5, Q to T, A to G or Z to B.") }
            return key
        }
        func text(on key: Key) throws -> String {
            _ = try store.open()
            guard let text = try store.read(key) else { throw Trouble(code: "empty", say: "\(key.name) is empty.") }
            return text
        }
        switch words[0] {
        case "help", "-h", "--help": return help
        case "state": return try state()
        case "read": return try json(["ok": true, "key": key(0).name, "text": text(on: key(0))])
        case "copy": try Clipboard.put(text(on: key(0)))
        case "put":
            guard more.count == 2 else { throw Trouble(code: "usage", say: "tuck put KEY TEXT") }
            guard let text = more[1] == "-" ? String(validating: FileHandle.standardInput.readDataToEndOfFile(), as: UTF8.self) : more[1] else { throw Trouble(code: "unreadable", say: "The input isn’t text that Tuck can read.") }
            _ = try store.open()
            try store.put(text, on: key(0), over: store.read(key(0)))
        case "delete": try store.remove(key(0), seen: text(on: key(0)))
        case "move": try store.move(key(0), to: key(1), seen: text(on: key(0)), there: store.read(key(1)))
        case "undo", "redo":
            guard let change = try store.undo(redo: words[0] == "redo") else { throw Trouble(code: "nothing", say: "There is nothing to \(words[0]).") }
            return json(["ok": true, "keys": change.keys])
        case "import":
            let arrival = try store.bringOver()
            return json(["ok": true, "brought": arrival.brought, "left": arrival.left])
        case "start-empty": _ = try store.open(ignoringOld: true)
        case "settings": try change(more); return try state()
        case "open", "close", "window", "quit", "press", "type", "click", "drag", "point", "hold", "screenshot":
            let full = words[0] == "screenshot" ? ["screenshot"] + more.map { $0.hasPrefix("/") ? $0 : FileManager.default.currentDirectoryPath + "/" + $0 } : words
            guard let answer = Door.ask(full) else { throw Trouble(code: "closed", say: "Tuck isn’t running.") }
            return answer
        default: throw Trouble(code: "usage", say: "Tuck doesn’t know “\(words[0])”. Try: tuck help")
        }
        return json(["ok": true])
    }

    private static func state() throws -> String {
        let store = Place.store, settings = Settings.now, arrival = Result { try store.open() }
        var keys: [String: Any] = [:]
        for key in Key.all {
            do { if let text = try store.read(key) { keys[key.name] = text } } catch { keys[key.name] = ["unreadable": store.path(key)] }
        }
        let shortcut = settings.shortcut ?? .usual
        var all: [String: Any] = ["ok": true, "keys": keys, "folder": store.home, "running": Door.ask(["window"]) != nil,
                                  "settings": ["shortcut": shortcut.name, "types": shortcut.types ?? "", "pocket": settings.pocket, "login": Login.isOn],
                                  "letters": Dictionary(uniqueKeysWithValues: Key.all.map { ($0.name, Letters.on($0)) })]
        if case .failure(let trouble as Trouble) = arrival { all["error"] = trouble.code; all["say"] = trouble.say }
        if let missing = try? store.missing(), !missing.isEmpty { all["missing"] = missing.count }
        return json(all)
    }

    private static func change(_ words: [String]) throws {
        if words.isEmpty { return }
        let usage = Trouble(code: "usage", say: "tuck settings shortcut alt+t | pocket on|off | login on|off")
        guard words.count == 2, words[0] == "shortcut" || ["on", "off"].contains(words[1]) else { throw usage }
        var settings = Settings.now
        switch words[0] {
        case "shortcut":
            guard let new = keys(words[1]).map({ Shortcut(code: $0.code, $0.flags) }), new.isUsable else { throw Trouble(code: "usage", say: "Name keys with cmd, alt or ctrl, such as alt+t.") }
            guard new == settings.shortcut || !new.isTaken else { throw Trouble(code: "taken", say: "\(new.name) is used by another app.") }
            settings.shortcut = new
        case "pocket": settings.pocket = words[1] == "on"
        case "login": return try Login.set(words[1] == "on")
        default: throw usage
        }
        try FileManager.default.createDirectory(atPath: Place.home, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try settings.save()
        _ = Door.ask(["reload"])
    }

    /// Reads keys such as shift+q: the key's code, what is held, and what it types.
    static func keys(_ text: String) -> (code: Int, flags: NSEvent.ModifierFlags, types: String)? {
        var parts = text.lowercased().split(separator: "+").map(String.init), flags: NSEvent.ModifierFlags = []
        guard let last = parts.popLast() else { return nil }
        for part in parts {
            guard let flag: NSEvent.ModifierFlags = ["cmd": .command, "shift": .shift, "alt": .option, "ctrl": .control][part] else { return nil }
            flags.insert(flag)
        }
        let named: [String: (Int, String)] = ["esc": (53, "\u{1b}"), "return": (36, "\r"), "tab": (48, flags.contains(.shift) ? "\u{19}" : "\t"), "space": (49, " "), "delete": (51, "\u{7f}"), "comma": (43, ","),
                                              "left": (123, "\u{f702}"), "right": (124, "\u{f703}"), "down": (125, "\u{f701}"), "up": (126, "\u{f700}")]
        if let (code, types) = named[last] { return (code, flags, types) }
        if last.first == "f", let number = UInt32(last.dropFirst()), 1...20 ~= number { return (Letters.functions[Int(number) - 1], flags, String(UnicodeScalar(0xf703 + number)!)) }
        // The twenty by their place, any other by what it types.
        return (Key(name: last)?.code ?? (0...50).first { Letters.typed($0, held: 0) == last }).map { ($0, flags, flags.contains(.shift) ? last.uppercased() : last) }
    }

    static func json(_ value: [String: Any]) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: value, options: [.sortedKeys, .withoutEscapingSlashes]) else { return "{\"ok\":false}" }
        let text = String(decoding: data, as: UTF8.self)
        return value["ok"] as? Bool == true ? text : "{\"ok\":false," + text.dropFirst().replacingOccurrences(of: ",\"ok\":false", with: "").replacingOccurrences(of: "\"ok\":false,", with: "")
    }
}

extension Shortcut {
    init(code: Int, _ flags: NSEvent.ModifierFlags) {
        self.init(code: code, held: (flags.contains(.command) ? 256 : 0) | (flags.contains(.shift) ? 512 : 0) | (flags.contains(.option) ? 2048 : 0) | (flags.contains(.control) ? 4096 : 0))
    }
}

extension Window {
    /// Does what the command line asks, by the same presses and clicks that a person would make, and says what the window shows then.
    func answer(_ words: [String]) -> String {
        let more = Array(words.dropFirst())
        switch words[0] {
        case "open": show()
        case "close": close()
        case "window": break
        case "quit": DispatchQueue.main.async { NSApp.terminate(nil) }
        case "reload": tuck.reload()
        case "press": for word in more { guard press(word) else { return Commands.json(["ok": false, "error": "usage", "say": "There is no key “\(word)”."]) } }
        case "type":
            guard let editor = firstResponder as? NSTextView else { return Commands.json(["ok": false, "error": "usage", "say": "There is no text box now."]) }
            editor.insertText(more.joined(separator: " "), replacementRange: NSRange(location: NSNotFound, length: 0))
        case "click", "point":
            guard let part = part(more.joined(separator: " ")) else { return Commands.json(["ok": false, "error": "name", "say": "There is no “\(more.joined(separator: " "))” now."]) }
            point(.mouseMoved, part.frame)
            if words[0] == "click" { point(.leftMouseDown, part.frame); point(.leftMouseUp, part.frame) }
        case "drag":
            guard more.count == 2, let from = part(more[0]), let to = part(more[1]) else { return Commands.json(["ok": false, "error": "usage", "say": "tuck drag KEY KEY"]) }
            point(.leftMouseDown, from.frame)
            for step in 1...8 { point(.leftMouseDragged, from.frame.offsetBy(dx: (to.frame.minX - from.frame.minX) * CGFloat(step) / 8, dy: (to.frame.minY - from.frame.minY) * CGFloat(step) / 8)) }
            point(.leftMouseUp, to.frame)
        case "hold": press("space", as: .flagsChanged, holding: more == ["shift"] ? .shift : [])
        case "screenshot":
            guard let path = more.first, let image = board.bitmapImageRepForCachingDisplay(in: board.bounds) else { break }
            board.cacheDisplay(in: board.bounds, to: image)
            guard let data = image.representation(using: .png, properties: [:]), (try? data.write(to: URL(fileURLWithPath: path))) != nil else { return Commands.json(["ok": false, "error": "disk", "say": "The picture couldn’t be saved."]) }
        default: return Commands.json(["ok": false, "error": "usage", "say": "The app doesn’t know “\(words[0])”."])
        }
        var state: [String: Any] = ["ok": true, "open": isVisible, "keyboard": isKeyWindow, "screen": tuck.screenName, "note": tuck.note.text, "names": board.parts.map(\.name).filter { !$0.isEmpty }, "on": board.parts.compactMap { if case .toggle(true) = $0.look { $0.name } else { nil } }]
        if let focus = board.focused { state["focus"] = focus.name }
        if let key = tuck.copied { state["copied"] = key.name }
        if case .editing = tuck.screen, let editor = board.editor { state["draft"] = tuck.draft; state["selected"] = (editor.string as NSString).substring(with: editor.selectedRange()) }
        return Commands.json(state)
    }

    private func part(_ name: String) -> Part? {
        board.parts.first { $0.act != nil && $0.name.caseInsensitiveCompare(name) == .orderedSame }
            ?? Key(name: name).flatMap { key in board.parts.first { if case .key(key) = $0.look { true } else { false } } }
    }

    @discardableResult private func press(_ word: String, as kind: NSEvent.EventType = .keyDown, holding: NSEvent.ModifierFlags? = nil) -> Bool {
        guard let (code, flags, types) = Commands.keys(word) else { return false }
        let isKey = kind == .keyDown
        guard let event = NSEvent.keyEvent(with: kind, location: .zero, modifierFlags: holding ?? flags, timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: windowNumber, context: nil,
                                           characters: isKey ? types : "", charactersIgnoringModifiers: isKey ? types : "", isARepeat: false, keyCode: UInt16(isKey ? code : 56)) else { return false }
        App.event = event
        defer { App.event = nil }
        if !flags.isDisjoint(with: [.command, .control]), performKeyEquivalent(with: event) { return true }
        sendEvent(event)
        return true
    }

    private func point(_ kind: NSEvent.EventType, _ frame: NSRect) {
        guard let event = NSEvent.mouseEvent(with: kind, location: NSPoint(x: frame.midX, y: Board.size.height - frame.midY), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) else { return }
        App.event = event
        defer { App.event = nil }
        kind == .mouseMoved ? board.mouseMoved(with: event) : sendEvent(event)
    }
}
