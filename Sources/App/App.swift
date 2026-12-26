import AppKit
import Carbon

/// The app from its start to its end. It waits for its shortcut without AppKit, which only comes in when there is something to show,
/// and some minutes after that it starts itself over to be small again.
enum App {
    enum Wish { case toggle, open, key(code: Int, shift: Bool), ask([String], (String) -> Void) }

    private static var wishes: [Wish] = []
    private static var window: Window? // There once AppKit is.
    /// The event that the command line made up, so that ⇧ counts there too.
    static var event: NSEvent?
    static var isShift: Bool { (event ?? NSApp.currentEvent)?.modifierFlags.contains(.shift) == true }

    static func start(isBack: Bool) -> Never {
        if getenv("MallocSpaceEfficient") == nil { // Gives freed memory back to macOS. It is read when a program starts.
            setenv("MallocSpaceEfficient", "1", 1)
            over(isBack ? ["-rest"] : [])
        }
        let isFirst = access(Place.home + "/keys", F_OK) != 0
        try? FileManager.default.createDirectory(atPath: Place.home, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        guard Door.listen({ words, reply in wish(.ask(words, reply)) }) else {
            _ = Door.ask(["open"])
            exit(0)
        }
        Hotkeys.pressed = { press in
            switch press {
            case .open: Hotkeys.catch(after: Settings.now.shortcut ?? .usual); wish(.toggle)
            case .key(let code, let shift): wish(.key(code: code, shift: shift))
            }
        }
        let settings = Settings.now
        Hotkeys.listen(to: Place.shortcut(settings))
        AEInstallEventHandler(AEEventClass(kCoreEventClass), AEEventID(kAEQuitApplication), { _, _, _ in exit(0) }, nil, false)
        AEInstallEventHandler(AEEventClass(kCoreEventClass), AEEventID(kAEReopenApplication), { _, _, _ in App.wish(.open); return OSErr(noErr) }, nil, false)
        if !isBack, Place.test == nil, isFirst || !Login.isOn || sinceLogin > 120 { wishes.append(.open) }

        // Helpers such as window managers greet every app that starts, and macOS then loads 3 MB to answer them. A program that starts over isn't greeted again.
        if !isBack { Timer.scheduledTimer(withTimeInterval: 5, repeats: false) { _ in if window == nil { over(["-rest"]) } } }

        var event: EventRef?
        while wishes.isEmpty, !settings.pocket {
            guard ReceiveNextEvent(0, nil, -1, true, &event) == noErr, let now = event else { continue }
            if GetEventClass(now) == OSType(kEventClassAppleEvent) { AEProcessEvent(now) } else { SendEventToEventTarget(now, GetEventDispatcherTarget()) }
            ReleaseEvent(now)
        }
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        glance()
        window = Window(hasPocket: settings.pocket)
        glance()
        grant()
        app.run()
        exit(0)
    }

    /// Starts this program over in the same process. The shortcut is away for about 30 ms.
    static func over(_ words: [String]) {
        var arguments = ([Bundle.main.executablePath!] + words).map { strdup($0) } + [nil]
        execv(arguments[0], &arguments)
    }

    private static func wish(_ new: Wish) {
        if window == nil, case .ask(let words, let reply) = new, let answer = whileWaiting(words) { return reply(answer) }
        wishes.append(new)
        if window == nil { QuitEventLoop(GetMainEventLoop()) } else { grant() }
    }

    /// What can be answered without a window.
    private static func whileWaiting(_ words: [String]) -> String? {
        switch words.first {
        case "quit": DispatchQueue.main.async { exit(0) }; return "{\"ok\":true}"
        case "window", "close": return "{\"ok\":true,\"open\":false,\"waiting\":true}"
        case "reload" where !Settings.now.pocket: Hotkeys.listen(to: Place.shortcut(.now)); return "{\"ok\":true}"
        default: return nil
        }
    }

    private static func grant() {
        while !wishes.isEmpty, let window {
            switch wishes.removeFirst() {
            case .toggle: window.isVisible && !window.isLeaving ? window.close() : window.open(copied: copied)
            case .open: window.show()
            case .key(let code, let shift): window.board.key(code, shift: shift)
            case .ask(let words, let reply): reply(window.answer(words))
            }
            copied = nil
        }
    }

    /// A quick hand presses ⌥T and the key before there is a window. The text is copied at once, and the window then only shows that it was.
    private static func glance() {
        var kind = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)), event: EventRef?
        while ReceiveNextEvent(1, &kind, 0, true, &event) == noErr, let now = event {
            SendEventToEventTarget(now, GetEventDispatcherTarget())
            ReleaseEvent(now)
        }
        guard copied == nil, wishes.count > 1, case .toggle = wishes[0], case .key(let code, false) = wishes[1],
              let key = Key(code: code), let text = try? Place.store.read(key), (try? Clipboard.put(text)) != nil else { return }
        Hotkeys.release()
        copied = key
        wishes.remove(at: 1)
    }
    private static var copied: Key?

    private static var sinceLogin: Double {
        setutxent()
        defer { endutxent() }
        while let entry = getutxent() {
            if entry.pointee.ut_type == USER_PROCESS, withUnsafeBytes(of: entry.pointee.ut_line, { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }) == "console" {
                return Double(time(nil) - entry.pointee.ut_tv.tv_sec)
            }
        }
        return .infinity
    }
}

/// The window, and the pocket in the menu bar if it is wanted.
final class Window: NSPanel, NSWindowDelegate, NSApplicationDelegate {
    let tuck = Tuck()
    private(set) lazy var board = Board(tuck)
    private(set) var isLeaving = false
    private var pocket: NSStatusItem?, watched: [DispatchSourceFileSystemObject] = [], rest: Timer?, grip: Timer?

    init(hasPocket: Bool) {
        super.init(contentRect: NSRect(origin: .zero, size: Board.size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        (isOpaque, backgroundColor, hasShadow, hidesOnDeactivate, isReleasedWhenClosed, animationBehavior) = (false, .clear, true, false, false, .none)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        level = Place.isHidden ? NSWindow.Level(Int(CGWindowLevelForKey(.desktopWindow)) - 1) : .popUpMenu
        if let look = Place.variable("TUCK_LOOK") { appearance = NSAppearance(named: look == "dark" ? .darkAqua : .aqua) }
        (title, contentView, delegate, NSApp.delegate) = ("Tuck", board, self, self)
        makeFirstResponder(board)
        tuck.changed = { [unowned self] in
            board.refresh()
            if (pocket != nil) != tuck.settings.pocket { showPocket(tuck.settings.pocket) }
        }
        tuck.isCopied = { [unowned self] in leave(after: 0.14) }
        tuck.isOver = { [unowned self] in close() }
        if hasPocket { showPocket(true) }
    }

    // MARK: Coming and going

    override var canBecomeKey: Bool { !isLeaving && !Place.isHidden }

    /// Opens it another way than with the shortcut.
    func show() { if !isVisible || isLeaving { open(byShortcut: false) } }

    func open(byShortcut: Bool = true, copied key: Key? = nil) {
        rest?.invalidate()
        isLeaving = key != nil
        tuck.open(byShortcut: byShortcut, copied: key)
        let screen = NSScreen.main ?? NSScreen.screens[0], space = screen.visibleFrame
        let under = pocket?.button?.window.map { $0.frame.midX - Board.size.width / 2 } ?? .infinity
        setFrameOrigin(NSPoint(x: max(space.minX + 14, min(under, space.maxX - Board.size.width - 14)), y: space.maxY - Board.size.height - 10))
        watch(true)
        if Place.isHidden { orderBack(nil) } else if isLeaving { orderFrontRegardless() } else { makeKeyAndOrderFront(nil) }
        if isLeaving { leave(after: 0.25) }
        grip?.invalidate()
        grip = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: false) { _ in Hotkeys.release() }
    }

    override func close() {
        isLeaving = false
        orderOut(nil)
        board.forget()
        tuck.closed()
        watch(false)
        Hotkeys.release()
        restLater(Place.patience)
    }

    /// The text is copied. The keyboard goes back to the app in front at once, so ⌘V works there while the key is still lit.
    private func leave(after seconds: Double) {
        Hotkeys.release()
        if isKeyWindow {
            isLeaving = true
            orderOut(nil)
            orderFrontRegardless()
        }
        isLeaving = true
        Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [weak self] _ in if self?.isLeaving == true { self?.close() } }
    }

    /// Gives the memory back, but not while something typed isn't saved, and not while the person is typing anywhere.
    private func restLater(_ seconds: Double) {
        rest?.invalidate()
        guard !tuck.settings.pocket else { return }
        rest = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [unowned self] _ in
            guard !isVisible, !tuck.isUnfinished else { return }
            if Place.test == nil, CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: .keyDown) < 30 { return restLater(30) }
            App.over(["-rest"])
        }
        rest?.tolerance = seconds / 10
    }

    /// Another copy, the command line or a text editor may change the keys while they are shown.
    private func watch(_ on: Bool) {
        watched.forEach { $0.cancel() }
        // The folder tells of files that come and go, and each file of what is written into it.
        watched = (on ? [Place.home + "/keys"] + Key.all.map(Place.store.path) : []).compactMap { path in
            let file = Darwin.open(path, O_EVTONLY | O_CLOEXEC)
            guard file >= 0 else { return nil }
            let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: file, eventMask: .write, queue: .main)
            source.setEventHandler { [unowned self] in watch(true); if tuck.screen == .keys { tuck.look() } }
            source.setCancelHandler { Darwin.close(file) }
            source.resume()
            return source
        }
    }

    func windowDidBecomeKey(_ notification: Notification) { DispatchQueue.main.async { Hotkeys.release() } }
    func windowDidResignKey(_ notification: Notification) { if isVisible, !isLeaving { close() } }
    func applicationShouldHandleReopen(_ app: NSApplication, hasVisibleWindows: Bool) -> Bool {
        show()
        return false
    }

    private func showPocket(_ on: Bool) {
        if let pocket { NSStatusBar.system.removeStatusItem(pocket) }
        pocket = nil
        guard on, !Place.isHidden else { return }
        pocket = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            let scale = NSAffineTransform()
            scale.scale(by: 18 / 640)
            scale.translateX(by: -192, yBy: -215)
            scale.concat()
            let card = NSBezierPath(roundedRect: NSRect(x: 372, y: 260, width: 280, height: 300), xRadius: 50, yRadius: 50), front = NSBezierPath()
            card.lineWidth = 46
            card.stroke()
            front.move(to: NSPoint(x: 252, y: 452))
            front.curve(to: NSPoint(x: 772, y: 452), controlPoint1: NSPoint(x: 382, y: 552), controlPoint2: NSPoint(x: 642, y: 552))
            front.line(to: NSPoint(x: 772, y: 636))
            front.appendArc(withCenter: NSPoint(x: 628, y: 636), radius: 144, startAngle: 0, endAngle: 90)
            front.line(to: NSPoint(x: 396, y: 780))
            front.appendArc(withCenter: NSPoint(x: 396, y: 636), radius: 144, startAngle: 90, endAngle: 180)
            front.close()
            front.fill()
            return true
        }
        image.isTemplate = true
        pocket!.button!.image = image
        pocket!.button!.setAccessibilityLabel("Tuck")
        (pocket!.button!.target, pocket!.button!.action) = (self, #selector(pressPocket))
    }
    @objc private func pressPocket() { isVisible ? close() : open() }

    // MARK: Keys with ⌘

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if tuck.isRecording { board.keyDown(with: event); return true }
        guard event.modifierFlags.contains(.command) else { return false }
        let editor = firstResponder as? Editor, shift = event.modifierFlags.contains(.shift)
        switch (event.charactersIgnoringModifiers?.lowercased(), editor) {
        case ("z", let editor?): editor.takeBack(redo: shift)
        case ("z", nil): tuck.undo(redo: shift)
        case ("x", let editor?): editor.cut(nil)
        case ("c", let editor?): editor.copy(nil)
        case ("v", let editor?): editor.paste(nil)
        case ("a", let editor?): editor.selectAll(nil)
        case (",", _): tuck.toggleSettings()
        case ("w", _): close()
        default: return false
        }
        return true
    }
}
