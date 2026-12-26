import AppKit

/// One thing on the panel that can be seen or pressed.
struct Part {
    enum Look { case key(Key), pencil(Key), button(isMain: Bool = false, isBad: Bool = false), gear(isOn: Bool), toggle(isOn: Bool), words(NSColor, size: CGFloat = 13, line: CGFloat = 17, isBold: Bool = false), sample(String, String), rule }
    let name: String, look: Look, frame: NSRect
    var act: (() -> Void)?

    var isKey: Bool { if case .key = look { true } else { false } }
}

/// The colours of the design: calm beside other work, and cream all over while there is no text yet. Every text on them has a contrast of 4.8 to 1 or more.
struct Paint {
    let body, cap, well, key, soft, go, onGo, bad, off: NSColor
    static let light = Paint(0xf4f2ec, 0xffffff, 0xe5e1d6, 0x0b0d12, 0x57544b, 0xbf3f0a, 0xfff3e2, 0xb81d0c, 0x8c8778)
    static let dark = Paint(0x13161f, 0x262b38, 0x07080b, 0xf5f6f8, 0xaab0be, 0xfff3e2, 0x191412, 0xff9a8f, 0x687087)
    static let cream = Paint(0xfff3e2, 0xffffff, 0xf0e2cd, 0x191412, 0x5e4e40, 0xbf3f0a, 0xfff3e2, 0xb81d0c, 0x8c7a66)

    private init(_ colors: Int...) {
        let c = colors.map { NSColor(srgbRed: CGFloat($0 >> 16) / 255, green: CGFloat($0 >> 8 & 255) / 255, blue: CGFloat($0 & 255) / 255, alpha: 1) }
        (body, cap, well, key, soft, go, onGo, bad, off) = (c[0], c[1], c[2], c[3], c[4], c[5], c[6], c[7], c[8])
    }
}

/// The left half of the keyboard. It is one drawing made from a list of parts, and clicks, the Tab key, VoiceOver and the command line use that list too.
final class Board: NSView, NSTextViewDelegate {
    static let size = NSSize(width: 640, height: 396)
    let tuck: Tuck
    private(set) var parts: [Part] = []
    private(set) var focus: String?
    /// Made for the first text that is changed, and kept here, as nothing else holds it while it isn't shown.
    private var box: NSScrollView?
    var editor: NSTextView? { box?.documentView as? NSTextView }
    private var hover: String?, pressed: String?, isShift = false
    private var drag: (key: Key, start: NSPoint, now: NSPoint)?
    private var shown = Tuck.Screen.keys

    init(_ tuck: Tuck) {
        self.tuck = tuck
        super.init(frame: NSRect(origin: .zero, size: Self.size))
        wantsLayer = true
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways], owner: self))
        setAccessibilityRole(.group)
        setAccessibilityLabel("Tuck")
    }
    required init?(coder: NSCoder) { fatalError() }
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    // MARK: What is on it

    private var isEmpty: Bool { tuck.held.allSatisfy { $0 == .empty } }
    private var paint: Paint { tuck.screen == .keys && (isEmpty || tuck.note.more != nil) ? .cream : effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? .dark : .light }

    func refresh() {
        if shown != tuck.screen { (focus, hover, drag) = (nil, nil, nil) }
        parts = switch tuck.screen {
        case .keys, .moving: keys() + footer()
        case .editing(let key, let over): editing(key, isNew: over == nil)
        case .settings: settings()
        case .unreadable: unreadable()
        }
        if let focus, !parts.contains(where: { $0.name == focus }) { self.focus = nil }
        showEditor()
        shown = tuck.screen
        setAccessibilityChildren(parts.filter { if case .rule = $0.look { false } else { true } }.map { Element($0, self) } + (box?.superview == nil ? [] : [box!]))
        needsDisplay = true
    }

    private func frame(_ key: Key) -> NSRect {
        let row = key.index / 5
        return NSRect(x: CGFloat(14 + [0, 14, 26, 48][row] + key.index % 5 * 114), y: CGFloat(14 + row * 83), width: 108, height: 77)
    }
    private func letter(_ key: Key) -> String { tuck.letters[key.index] }
    private func text(_ key: Key) -> String? { if case .text(let text) = tuck.held[key.index] { text } else { nil } }

    private func keys() -> [Part] {
        let isMoving = tuck.screen != .keys
        return Key.all.flatMap { key -> [Part] in
            let letter = letter(key), text = text(key)
            let name = isMoving ? "Move to \(letter)" : text.map { "\(letter): \($0.brief(60))" } ?? (tuck.held[key.index] == .empty ? "\(letter): empty, add a text" : "\(letter): can’t be read")
            let cap = Part(name: name, look: .key(key), frame: frame(key)) { [tuck] in tuck.press(key, shift: App.isShift) }
            guard !isMoving, text != nil else { return [cap] }
            return [cap, Part(name: "Change \(letter)", look: .pencil(key), frame: NSRect(x: cap.frame.maxX - 27, y: cap.frame.minY + 3, width: 24, height: 24)) { [tuck] in tuck.edit(key) }]
        }
    }

    private func footer() -> [Part] {
        let gear = Part(name: "Settings", look: .gear(isOn: false), frame: NSRect(x: 596, y: 354, width: 30, height: 30)) { [tuck] in tuck.toggleSettings() }
        var buttons: [Part] = []
        if case .moving = tuck.screen { buttons = [button("Cancel", right: 588) { [tuck] in tuck.home() }] }
        else if tuck.note.canUndo { buttons = [button("Undo", right: 588) { [tuck] in tuck.undo() }] }
        let note = tuck.note.text.isEmpty && isEmpty ? Tuck.Note(text: "Press a key to put a text on it.", more: "\(tuck.shortcut.name) opens this in any app.") : tuck.note
        if let more = note.more, tuck.screen == .keys {
            return [Part(name: note.text, look: .words(paint.key, size: 26, line: 30), frame: NSRect(x: 17, y: 342, width: 570, height: 30)), Part(name: more, look: .words(paint.soft), frame: NSRect(x: 18, y: 372, width: 570, height: 17)), gear]
        }
        let line = note.text.isEmpty ? (tuck.screen == .keys ? pointedText : nil) ?? "Hold ⇧ and press a key to change it." : note.text
        return [words(line, x: 18, right: (buttons.first?.frame.minX ?? 596) - 8, isBad: tuck.note.isBad)] + buttons + [gear]
    }

    /// The whole text of the key under the pointer, or of the one chosen with the arrows.
    private var pointedText: String? {
        guard let name = hover ?? focus, let part = parts.first(where: { $0.name == name }) else { return nil }
        switch part.look {
        case .key(let key), .pencil(let key): return text(key)?.brief(240)
        default: return nil
        }
    }

    private func editing(_ key: Key, isNew: Bool) -> [Part] {
        var parts = [Part(name: "\(letter(key)): \(isNew ? "New text" : "Changing")", look: .sample(letter(key), isNew ? "New text" : "Changing"), frame: NSRect(x: 14, y: 14, width: 108, height: 77))]
        if !isNew, !tuck.isUnfinished { parts.append(button("Move", x: 14, y: 101) { [tuck] in tuck.startMoving() }) }
        let save = button("Save", right: 626, isMain: true) { [tuck] in tuck.save() }, cancel = button("Cancel", right: save.frame.minX - 8) { [tuck] in tuck.home() }
        var left: CGFloat = 18, right = cancel.frame.minX - 8, more: [Part] = []
        if !isNew {
            more = [button("Delete", x: 14, y: 354, isBad: true) { [tuck] in tuck.remove() }]
            left = more[0].frame.maxX + 10
        }
        if tuck.note.text.isEmpty, tuck.draft.isEmpty || !isNew, Copied.isThere, !Copied.isOpen || Copied.text.map({ !$0.isExactly(tuck.draft.tidy) }) == true {
            more.append(button("Use what you copied", right: right) { [tuck] in tuck.useCopied() })
            right = more.last!.frame.minX - 8
        }
        return parts + more + [words(tuck.note.text, x: left, right: right, isBad: tuck.note.isBad), cancel, save]
    }

    private func settings() -> [Part] {
        var parts = [Part(name: "Settings", look: .words(paint.key, size: 15, line: 20, isBold: true), frame: NSRect(x: 20, y: 20, width: 300, height: 20))], y: CGFloat = 46
        func row(_ title: String, _ detail: String = "", isBad: Bool = false, _ controls: (CGFloat) -> [Part]) {
            parts.append(Part(name: "", look: .rule, frame: NSRect(x: 20, y: y, width: 600, height: 1)))
            let side = controls(y + 24), width = (side.map(\.frame.minX).min() ?? 620) - 36
            parts.append(Part(name: title, look: .words(paint.key, line: 18), frame: NSRect(x: 20, y: y + (detail.isEmpty ? 15 : 7), width: width, height: 18)))
            if !detail.isEmpty { parts.append(Part(name: detail, look: .words(isBad ? paint.bad : paint.soft, line: 16), frame: NSRect(x: 20, y: y + 25, width: width, height: 16))) }
            parts += side
            y += 48
        }
        let types = tuck.shortcut.types.map { "Works in every app. Without Tuck it types \($0)." } ?? "Works in every app"
        let detail = tuck.isRecording ? "Press the new keys, or Esc to keep the old ones" : tuck.note.isBad ? tuck.note.text : types
        row("Open Tuck with", detail, isBad: tuck.note.isBad && !tuck.isRecording) { middle in
            let change = button(tuck.isRecording ? "Stop" : "Change", right: 620, y: middle - 15) { [tuck] in tuck.record() }
            let name = tuck.isRecording ? "…" : tuck.shortcut.name, width = max(30, measure(name, bold: true) + 16)
            return [Part(name: name, look: .sample("", name), frame: NSRect(x: change.frame.minX - 8 - width, y: middle - 12, width: width, height: 24)), change]
        }
        func toggle(_ name: String, _ isOn: Bool, _ act: @escaping () -> Void) -> (CGFloat) -> [Part] {
            { [Part(name: name, look: .toggle(isOn: isOn), frame: NSRect(x: 580, y: $0 - 12, width: 40, height: 24), act: act)] }
        }
        row("Open when you log in", "", toggle("Open when you log in", Login.isOn) { [tuck] in tuck.toggleLogin() })
        row("Pocket in the menu bar", "Tuck then needs about three times the memory while it waits", toggle("Pocket in the menu bar", tuck.settings.pocket) { [tuck] in tuck.togglePocket() })
        row("Your texts are files on this Mac", tuck.note.isBad ? "" : tuck.note.text) { middle in [button("Show in Finder", right: 620, y: middle - 15) { [tuck] in tuck.showFiles() }] }
        if tuck.missing > 0 {
            row("\(tuck.missing) \(tuck.missing == 1 ? "text" : "texts") from the old Tuck \(tuck.missing == 1 ? "isn’t" : "aren’t") on a key") { middle in [button("Bring over", right: 620, y: middle - 15) { [tuck] in tuck.bringOver() }] }
        }
        row("Tuck 2.0") { middle in [button("Quit Tuck", right: 620, y: middle - 15) { NSApp.terminate(nil) }] }
        return parts + [button("Done", right: 626, isMain: true) { [tuck] in tuck.home() }]
    }

    private func unreadable() -> [Part] {
        let again = button("Try again", x: 20, y: 98, isMain: true) { [tuck] in tuck.start(empty: false) }
        let show = button("Show in Finder", x: again.frame.maxX + 8, y: 98) { [tuck] in tuck.showFiles() }
        return [Part(name: "Tuck can’t read the old Tuck’s file", look: .words(paint.key, size: 15, line: 20, isBold: true), frame: NSRect(x: 20, y: 20, width: 500, height: 20)),
                Part(name: "Your texts are still in it. Tuck won’t write to that file, even if you start with empty keys.", look: .words(paint.soft, line: 19), frame: NSRect(x: 20, y: 46, width: 480, height: 38)),
                again, show, button("Start with empty keys", x: show.frame.maxX + 8, y: 98) { [tuck] in tuck.start(empty: true) },
                words(tuck.note.text, x: 18, right: 620, isBad: tuck.note.isBad)]
    }

    private func button(_ name: String, x: CGFloat? = nil, right: CGFloat = 0, y: CGFloat = 354, isMain: Bool = false, isBad: Bool = false, act: @escaping () -> Void) -> Part {
        let width = measure(name) + 26
        return Part(name: name, look: .button(isMain: isMain, isBad: isBad), frame: NSRect(x: x ?? right - width, y: y, width: width, height: 30), act: act)
    }
    private func words(_ text: String, x: CGFloat, right: CGFloat, isBad: Bool) -> Part {
        let height: CGFloat = measure(text) > right - x ? 34 : 17
        return Part(name: text, look: .words(isBad ? paint.bad : paint.soft), frame: NSRect(x: x, y: 369 - height / 2, width: right - x, height: height))
    }
    private func measure(_ text: String, bold: Bool = false) -> CGFloat { ceil((String(text.prefix(300)) as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 13, weight: bold ? .semibold : .regular)]).width) }

    // MARK: Drawing

    override var wantsUpdateLayer: Bool { true }
    /// Hands macOS a finished picture. When a view draws in macOS's own way, the second time goes through the graphics chip, and that takes 60 MB.
    override func updateLayer() {
        let scale = window?.backingScaleFactor ?? 2, size = Self.size
        guard let picture = CGContext(data: nil, width: Int(size.width * scale), height: Int(size.height * scale), bitsPerComponent: 8, bytesPerRow: 0,
                                      space: window?.colorSpace?.cgColorSpace ?? CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return }
        picture.translateBy(x: 0, y: size.height * scale)
        picture.scaleBy(x: scale, y: -scale)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: picture, flipped: true)
        drawAll()
        NSGraphicsContext.restoreGraphicsState()
        (layer!.contents, layer!.contentsScale) = (picture.makeImage(), scale)
    }

    private func drawAll() {
        let paint = paint
        round(bounds, 20, paint.body)
        for part in parts where drag.map({ part.isKey && part.frame == frame($0.key) }) != true { draw(part, paint) }
        if let drag, let part = parts.first(where: { $0.isKey && $0.frame == frame(drag.key) }) {
            let lift = NSAffineTransform()
            lift.translateX(by: drag.now.x - drag.start.x, yBy: drag.now.y - drag.start.y)
            lift.concat()
            draw(part, paint)
        }
    }

    private func draw(_ part: Part, _ paint: Paint) {
        let frame = part.frame, isHover = hover == part.name, isPressed = pressed == part.name && isHover
        switch part.look {
        case .key(let key):
            let text = text(key), isFrom = if case .moving(key, _) = tuck.screen { true } else { false }
            let isLit = tuck.copied == key || isFrom, isEmpty = tuck.held[key.index] == .empty, isLow = isPressed || tuck.copied == key
            let face = isLow ? frame.offsetBy(dx: 0, dy: 1) : frame
            round(face, 10, isLit ? paint.go : isEmpty ? paint.well : paint.cap)
            let ink = isLit ? paint.onGo : isEmpty ? paint.soft : paint.key, soft = isLit ? paint.onGo : isHover || focus == part.name ? paint.key : paint.soft
            if self.isEmpty {
                write(letter(key), NSRect(x: face.minX + 9, y: face.minY + 6, width: 96, height: 64), 60, 64, isHover || focus == part.name ? paint.go : paint.key, isBold: true)
                break
            }
            write(letter(key), NSRect(x: face.minX + 9, y: face.minY + 7, width: 70, height: 15), 13, 15, ink, isBold: true)
            let line = text ?? (tuck.held[key.index] == .unreadable ? "Can’t be read" : isHover || focus == part.name ? "Add a text" : "")
            write(line.plain.prefix(160).replacingOccurrences(of: "@", with: "@\u{200b}"), NSRect(x: face.minX + 9, y: face.minY + 24, width: 92, height: 45), 13, 15, tuck.held[key.index] == .unreadable ? paint.bad : soft)
            if let drag, drag.key != key, frame.contains(drag.now) { ring(face, 10, paint.go) }
        case .pencil(let key):
            let over = hover == part.name || hover == parts.first { if case .key(key) = $0.look { true } else { false } }?.name
            guard over || isShift || focus == part.name else { return }
            if hover == part.name { round(frame, 6, paint.body) }
            let ink = isShift ? paint.go : hover == part.name ? paint.key : paint.soft
            Glyph.pencil.draw(in: frame, ink)
        case .button(let isMain, let isBad):
            let face = isPressed ? frame.offsetBy(dx: 0, dy: 1) : frame
            round(face, 8, isMain ? paint.go : paint.cap)
            write(part.name, face.insetBy(dx: 0, dy: 6.5), 13, 17, isMain ? paint.onGo : isBad ? paint.bad : paint.key, .center)
        case .gear:
            if isHover { round(frame, 8, paint.well) }
            Glyph.gear.draw(in: frame, isHover ? paint.key : paint.soft)
        case .toggle(let isOn):
            round(frame, 12, isOn ? paint.go : paint.off)
            round(NSRect(x: frame.minX + (isOn ? 19 : 3), y: frame.minY + 3, width: 18, height: 18), 9, isOn ? paint.onGo : .white)
        case .words(let color, let size, let line, let isBold): write(part.name, frame, size, line, color, isBold: isBold)
        case .sample(let letter, let text):
            let isKey = !letter.isEmpty
            round(frame, isKey ? 10 : 6, paint.cap)
            if isKey {
                write(letter, NSRect(x: frame.minX + 9, y: frame.minY + 7, width: 70, height: 15), 13, 15, paint.key, isBold: true)
                write(text, NSRect(x: frame.minX + 9, y: frame.minY + 24, width: 92, height: 15), 13, 15, paint.soft)
            } else { write(text, frame.insetBy(dx: 0, dy: 3.5), 13, 17, paint.key, .center, isBold: true) }
        case .rule: paint.well.setFill(); frame.fill()
        }
        if focus == part.name, part.act != nil { ring(frame, part.isKey ? 10 : 8, paint.go) }
    }

    private func round(_ frame: NSRect, _ radius: CGFloat, _ color: NSColor) {
        color.setFill()
        NSBezierPath(roundedRect: frame, xRadius: radius, yRadius: radius).fill()
    }
    private func ring(_ frame: NSRect, _ radius: CGFloat, _ color: NSColor) {
        color.setStroke()
        let path = NSBezierPath(roundedRect: frame.insetBy(dx: -2, dy: -2), xRadius: radius + 2, yRadius: radius + 2)
        path.lineWidth = 2
        path.stroke()
    }
    private func write(_ text: String, _ frame: NSRect, _ size: CGFloat, _ line: CGFloat, _ color: NSColor, _ side: NSTextAlignment = .natural, isBold: Bool = false) {
        guard !text.isEmpty else { return }
        let style = NSMutableParagraphStyle(), isBig = size > 20, font = NSFont.systemFont(ofSize: size, weight: isBold && isBig ? .bold : isBold || isBig ? .semibold : .regular)
        (style.minimumLineHeight, style.maximumLineHeight, style.alignment, style.lineBreakMode) = (line, line, side, .byWordWrapping)
        (text as NSString).draw(with: frame, options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine], attributes: [.font: font, .foregroundColor: color, .paragraphStyle: style, .kern: isBig ? size * (isBold ? -0.05 : -0.026) : 0, .baselineOffset: (line - font.ascender + font.descender) / 2], context: nil)
    }

    /// The next opening starts without the last one's choice.
    func forget() { (focus, hover, pressed, pressedAt, drag, isShift) = (nil, nil, nil, nil, nil, false) }

    // MARK: Pointer

    func part(at point: NSPoint) -> Part? { parts.last { $0.act != nil && $0.frame.contains(point) } }
    private func point(_ event: NSEvent) -> NSPoint { convert(event.locationInWindow, from: nil) }

    override func mouseMoved(with event: NSEvent) {
        let name = part(at: point(event))?.name
        guard name != hover else { return }
        hover = name
        refresh()
    }
    override func mouseExited(with event: NSEvent) { hover = nil; refresh() }
    override func mouseDown(with event: NSEvent) {
        hover = part(at: point(event))?.name
        (pressed, focus) = (hover, nil)
        needsDisplay = true
    }
    override func mouseDragged(with event: NSEvent) {
        let now = point(event), start = drag?.start ?? pressedAt ?? now
        if drag == nil {
            pressedAt = start
            guard tuck.screen == .keys, hypot(now.x - start.x, now.y - start.y) > 6 || !frameOfPressed.contains(now), case .key(let key)? = parts.first(where: { $0.name == pressed })?.look, text(key) != nil else {
                hover = part(at: now)?.name
                return needsDisplay = true
            }
            drag = (key, start, now)
        }
        drag!.now = now
        needsDisplay = true
    }
    private var pressedAt: NSPoint?
    private var frameOfPressed: NSRect { parts.first { $0.name == pressed }?.frame ?? .zero }
    override func mouseUp(with event: NSEvent) {
        let now = point(event), target = part(at: now), was = pressed
        (pressed, pressedAt) = (nil, nil)
        if let from = drag?.key {
            drag = nil
            if let seen = text(from), let to = Key.all.first(where: { frame($0).contains(now) }) { tuck.move(from, seen, to: to, tuck.held[to.index]) } else { refresh() }
        } else if let target, target.name == was { target.act?() }
        refresh()
    }
    override func rightMouseDown(with event: NSEvent) {
        if tuck.screen == .keys, let key = Key.all.first(where: { frame($0).contains(point(event)) }) { tuck.edit(key) }
    }

    // MARK: Keyboard

    override func flagsChanged(with event: NSEvent) {
        isShift = event.modifierFlags.contains(.shift) && tuck.screen == .keys
        needsDisplay = true
    }

    override func keyDown(with event: NSEvent) {
        let flags = event.modifierFlags
        if tuck.isRecording { return record(event) }
        if event.isARepeat || flags.contains(.command) || flags.contains(.control) { return }
        key(Int(event.keyCode), shift: flags.contains(.shift))
    }

    private func record(_ event: NSEvent) {
        let flags = event.modifierFlags, code = Int(event.keyCode)
        if code == 53 { return tuck.record(nil) }
        let held = (flags.contains(.command) ? 256 : 0) | (flags.contains(.shift) ? 512 : 0) | (flags.contains(.option) ? 2048 : 0) | (flags.contains(.control) ? 4096 : 0)
        if held & ~512 != 0 || (96...122).contains(code) { tuck.record(Shortcut(code: code, held: held)) } // Without ⌃, ⌥ or ⌘ only a function key makes sense.
    }

    /// A key by its place. Also called for keys that were pressed before the panel was listening.
    func key(_ code: Int, shift: Bool) {
        switch code {
        case 53: tuck.screen == .keys || tuck.screen == .unreadable ? tuck.isOver() : tuck.home()
        case 48: walk(shift ? -1 : 1)
        case 36, 49, 76: if let focus, let part = parts.first(where: { $0.name == focus }) { act(part, shift) } else if tuck.screen == .settings { tuck.home() }
        case 123: step(-1)
        case 124: step(1)
        case 125: step(5)
        case 126: step(-5)
        default: if let key = Key(code: code) { tuck.press(key, shift: shift) }
        }
    }
    private func act(_ part: Part, _ shift: Bool) {
        if case .key(let key) = part.look { tuck.press(key, shift: shift) } else { part.act?() }
    }
    /// The arrows go from key to key.
    private func step(_ by: Int) {
        let caps = parts.filter(\.isKey)
        guard !caps.isEmpty else { return }
        let now = caps.firstIndex { $0.name == focus } ?? (by > 0 ? -by : caps.count)
        if caps.indices.contains(now + by) { focus = caps[now + by].name; refresh() }
    }
    /// Tab goes through everything that can be pressed.
    func walk(_ by: Int) {
        let all = parts.filter { $0.act != nil }
        guard !all.isEmpty else { return }
        let now = all.firstIndex { $0.name == focus } ?? (by > 0 ? -1 : all.count)
        focus = all[(now + by + all.count) % all.count].name
        window?.makeFirstResponder(self)
        refresh()
    }

    // MARK: The text box

    private func makeBox() -> NSScrollView {
        let scroll = NSScrollView(frame: NSRect(x: 134, y: 14, width: 492, height: 328))
        let text = Editor(frame: NSRect(origin: .zero, size: scroll.contentSize))
        (scroll.hasVerticalScroller, scroll.autohidesScrollers, scroll.documentView, scroll.wantsLayer) = (true, true, text, true)
        scroll.layer?.cornerRadius = 10
        (text.isVerticallyResizable, text.autoresizingMask, text.isRichText, text.allowsUndo, text.importsGraphics) = (true, .width, false, true, false)
        text.maxSize = NSSize(width: 1e7, height: 1e7)
        text.textContainerInset = NSSize(width: 9, height: 12)
        let style = NSMutableParagraphStyle()
        (style.minimumLineHeight, style.maximumLineHeight) = (20, 20)
        (text.font, text.defaultParagraphStyle, text.delegate) = (.systemFont(ofSize: 14), style, self)
        text.typingAttributes = [.font: NSFont.systemFont(ofSize: 14), .paragraphStyle: style]
        // The text is saved as it was typed.
        text.enabledTextCheckingTypes = 0
        (text.isContinuousSpellCheckingEnabled, text.isAutomaticQuoteSubstitutionEnabled, text.isAutomaticDashSubstitutionEnabled, text.isAutomaticTextReplacementEnabled, text.isAutomaticSpellingCorrectionEnabled) = (false, false, false, false, false)
        if #available(macOS 15, *) { text.writingToolsBehavior = .none }
        return scroll
    }

    private func showEditor() {
        guard case .editing(let key, _) = tuck.screen else {
            if shown != tuck.screen, let box, let editor { box.removeFromSuperview(); editor.string = ""; window?.makeFirstResponder(self) }
            return
        }
        let scroll = box ?? makeBox(), editor = scroll.documentView as! NSTextView, isNew = scroll.superview == nil
        box = scroll
        if isNew { addSubview(scroll); editor.undoManager?.removeAllActions() }
        (scroll.backgroundColor, editor.backgroundColor, editor.textColor, editor.insertionPointColor) = (paint.cap, paint.cap, paint.key, paint.go)
        editor.setAccessibilityLabel("Text on \(letter(key))")
        editor.setAccessibilityPlaceholderValue("Type or paste a text")
        if !editor.string.isExactly(tuck.draft) {
            editor.string = tuck.draft
            // What was only copied is selected, so typing replaces it.
            editor.setSelectedRange(isNew && text(key) == nil ? NSRange(location: 0, length: editor.string.utf16.count) : NSRange(location: editor.string.utf16.count, length: 0))
        }
        if focus == nil { window?.makeFirstResponder(editor) }
    }

    func textDidChange(_ notification: Notification) {
        tuck.type(editor!.string)
    }
    func textView(_ text: NSTextView, doCommandBy command: Selector) -> Bool {
        switch command {
        case #selector(NSResponder.insertNewline(_:)): App.isShift ? text.insertNewlineIgnoringFieldEditor(nil) : tuck.save()
        case #selector(NSResponder.cancelOperation(_:)): tuck.home()
        case #selector(NSResponder.insertTab(_:)): walk(1)
        case #selector(NSResponder.insertBacktab(_:)): walk(-1)
        default: return false
        }
        return true
    }
}

/// The two pictures on the panel.
enum Glyph {
    case pencil, gear
    func draw(in frame: NSRect, _ color: NSColor) {
        guard let image = NSImage(systemSymbolName: self == .pencil ? "pencil" : "gearshape", accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: self == .pencil ? 12 : 15, weight: .regular).applying(.init(paletteColors: [color]))) else { return }
        let size = image.size
        image.draw(in: NSRect(x: frame.midX - size.width / 2, y: frame.midY - size.height / 2, width: size.width, height: size.height), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }
}

/// The text box. It uses the clipboard that the rest of Tuck uses, so that a try never touches the person's own.
final class Editor: NSTextView {
    override func copy(_ sender: Any?) {
        guard selectedRange().length > 0 else { return }
        Copied.board.clearContents()
        Copied.board.setString((string as NSString).substring(with: selectedRange()), forType: .string)
    }
    /// AppKit doesn't tell its delegate when undo changed the text.
    func takeBack(redo: Bool) {
        redo ? undoManager?.redo() : undoManager?.undo()
        didChangeText()
    }
    override func cut(_ sender: Any?) { copy(sender); delete(sender) }
    override func paste(_ sender: Any?) { Copied.board.string(forType: .string).map { insertText($0, replacementRange: selectedRange()) } }
}

/// A part as VoiceOver and other helpers see it.
final class Element: NSAccessibilityElement {
    private let part: Part
    init(_ part: Part, _ board: Board) {
        self.part = part
        super.init()
        setAccessibilityParent(board)
        setAccessibilityFrameInParentSpace(NSRect(x: part.frame.minX, y: board.bounds.height - part.frame.maxY, width: part.frame.width, height: part.frame.height))
        switch part.look {
        case .words, .sample, .rule: setAccessibilityRole(.staticText); setAccessibilityValue(part.name)
        case .toggle(let isOn): setAccessibilityRole(.checkBox); setAccessibilitySubrole(.switch); setAccessibilityLabel(part.name); setAccessibilityValue(isOn ? 1 : 0)
        default: setAccessibilityRole(.button); setAccessibilityLabel(part.name)
        }
    }
    /// Answers first, because pressing may take this element away.
    override func accessibilityPerformPress() -> Bool { part.act.map { RunLoop.main.perform($0) } != nil }
}
