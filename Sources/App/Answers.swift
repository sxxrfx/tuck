import AppKit

extension Shortcut {
    init(code: Int, _ flags: NSEvent.ModifierFlags) {
        self.init(code: code, held: (flags.contains(.command) ? 256 : 0) | (flags.contains(.shift) ? 512 : 0) | (flags.contains(.option) ? 2048 : 0) | (flags.contains(.control) ? 4096 : 0))
    }
}

extension NSEvent.ModifierFlags {
    init(held: Int) {
        self = []
        for (bit, flag) in [(Shortcut.command, Self.command), (Shortcut.shift, .shift), (Shortcut.option, .option), (Shortcut.control, .control)] where held & bit != 0 { insert(flag) }
    }
}

extension Window {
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
        case "click", "right-click", "point":
            guard let part = part(more.joined(separator: " ")) else { return Commands.json(["ok": false, "error": "name", "say": "There is no “\(more.joined(separator: " "))” now."]) }
            point(.mouseMoved, part.frame)
            if words[0] == "click" { point(.leftMouseDown, part.frame); point(.leftMouseUp, part.frame) }
            if words[0] == "right-click" { point(.rightMouseDown, part.frame); point(.rightMouseUp, part.frame) }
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
        guard let (code, held, types) = Commands.keys(word) else { return false }
        let flags = NSEvent.ModifierFlags(held: held)
        let isKey = kind == .keyDown
        guard let event = NSEvent.keyEvent(with: kind, location: .zero, modifierFlags: holding ?? flags, timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: windowNumber, context: nil,
                                           characters: isKey ? types : "", charactersIgnoringModifiers: isKey ? types : "", isARepeat: false, keyCode: UInt16(isKey ? code : 56)) else { return false }
        App.madeUpEvent = event
        defer { App.madeUpEvent = nil }
        if !flags.isDisjoint(with: [.command, .control]), performKeyEquivalent(with: event) { return true }
        sendEvent(event)
        return true
    }

    private func point(_ kind: NSEvent.EventType, _ frame: NSRect) {
        guard let event = NSEvent.mouseEvent(with: kind, location: NSPoint(x: frame.midX, y: Board.size.height - frame.midY), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1) else { return }
        App.madeUpEvent = event
        defer { App.madeUpEvent = nil }
        kind == .mouseMoved ? board.mouseMoved(with: event) : sendEvent(event)
    }
}
