import AppKit
import TuckCore

/// Takes keyboard input without activating the app, so the app you were in stays in front
/// and a copied entry can be pasted straight away.
private final class GlassPanel: NSPanel {
    var onKeyEquivalent: (NSEvent) -> Bool = { _ in false }
    var onKeyDown: (NSEvent) -> Bool = { _ in false }

    override var canBecomeKey: Bool { true }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        onKeyEquivalent(event) || super.performKeyEquivalent(with: event)
    }

    override func keyDown(with event: NSEvent) {
        if !onKeyDown(event) { super.keyDown(with: event) }
    }
}

/// The clear area around the glass. Clicking it counts as clicking outside.
private final class MarginView: NSView {
    var onClick: () -> Void = {}

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { onClick() }
}

@MainActor
final class PanelController: NSObject, NSWindowDelegate {
    var onCopy: () -> Void = {}

    private let store: Store
    private let pasteboard: NSPasteboard
    private let button: NSStatusBarButton
    private let panel: GlassPanel
    private let glass = NSGlassEffectView()
    private let view = PanelView()
    /// Room for the glass's shadow, which the window would otherwise clip to a square.
    /// The top only has the gap below the menu bar, so it never covers the icon.
    private static let margin: CGFloat = 40
    private static let topMargin: CGFloat = 6
    private var monitor: Any?
    private var pendingClose: DispatchWorkItem?
    /// Where the panel hangs from, fixed while it is open so it can't follow a shifting menu bar.
    private var anchor = NSPoint.zero
    private var floor: CGFloat = 0

    init(store: Store, pasteboard: NSPasteboard, button: NSStatusBarButton) {
        self.store = store
        self.pasteboard = pasteboard
        self.button = button
        panel = GlassPanel(
            contentRect: NSRect(x: 0, y: 0, width: Metrics.width, height: 100),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        super.init()

        panel.level = .popUpMenu
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false  // The glass has its own; the window's draws square corners.
        panel.animationBehavior = .none
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.title = "Tuck"
        panel.delegate = self
        panel.onKeyEquivalent = { [weak self] in self?.handleKeyEquivalent($0) ?? false }
        panel.onKeyDown = { [weak self] in self?.handleKeyDown($0) ?? false }

        glass.cornerRadius = 22
        glass.contentView = view
        let outside = MarginView()
        outside.onClick = { [weak self] in self?.close() }
        outside.addSubview(glass)
        panel.contentView = outside

        view.newButton.target = self
        view.newButton.action = #selector(newPressed)
        view.deleteButton.target = self
        view.deleteButton.action = #selector(deletePressed)
        view.list.onPress = { [weak self] in self?.press($0) }
        view.editor.onSave = { [weak self] in self?.save($0) }
        view.editor.onCancel = { [weak self] in self?.endEditing() }
        place()
        refresh()
    }

    // MARK: Showing and hiding

    func toggle() {
        if panel.isVisible { close() } else { open() }
    }

    private func open() {
        pendingClose?.cancel()
        store.retryFailedSave()
        view.list.select(nil)
        place()
        refresh()
        view.scrollToTop()
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(view.isEditing ? view.editor.textView : view)
        view.list.selectUnderPointer()
        // The button clears its highlight when the mouse goes up, so set it after that.
        DispatchQueue.main.async { [self] in button.highlight(panel.isVisible) }
        monitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.clickedElsewhere() }
        }
    }

    func close() {
        guard panel.isVisible else { return }
        pendingClose?.cancel()
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        panel.orderOut(nil)
        button.highlight(false)
        view.list.isDeleting = false
        // A half-written entry stays, so you can leave to copy something for it.
        if view.editor.isEmpty { view.isEditing = false }
        for row in view.list.rows { row.isCopied = false }
    }

    private func clickedElsewhere() {
        // The status button toggles the panel itself; closing here too would reopen it.
        if let window = button.window, window.frame.contains(NSEvent.mouseLocation) { return }
        close()
    }

    func windowDidResignKey(_ notification: Notification) {
        guard let window = button.window, !window.frame.contains(NSEvent.mouseLocation) else { return }
        close()
    }

    private func refresh() {
        view.update(store)
        // Only grows while open: shrinking as you delete would pull the edge around.
        let wanted = panel.isVisible ? max(view.fittingHeight, glass.frame.height) : view.fittingHeight
        let height = min(wanted, anchor.y - floor)
        let frame = NSRect(
            x: anchor.x - Self.margin, y: anchor.y - height - Self.margin,
            width: Metrics.width + Self.margin * 2, height: height + Self.margin + Self.topMargin)
        // Lay out before drawing, so no frame shows the new size with the old contents.
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0
            context.allowsImplicitAnimation = false
            if panel.frame != frame { panel.setFrame(frame, display: false) }
            glass.frame = NSRect(
                x: Self.margin, y: Self.topMargin, width: Metrics.width, height: height)
            panel.contentView?.layoutSubtreeIfNeeded()
            view.layoutSubtreeIfNeeded()
        }
        panel.displayIfNeeded()
    }

    private func place() {
        guard let window = button.window, let screen = window.screen ?? NSScreen.main else { return }
        let area = screen.visibleFrame.insetBy(dx: 8, dy: 8)
        let x = window.frame.midX - Metrics.width / 2
        anchor = NSPoint(
            x: min(max(x, area.minX), area.maxX - Metrics.width).rounded(),
            y: min(window.frame.minY - Self.topMargin, area.maxY).rounded())
        floor = area.minY
    }

    // MARK: Actions

    private func press(_ row: RowView) {
        if view.list.isDeleting {
            delete(row)
            view.list.selectUnderPointer()
        } else {
            copy(row)
        }
    }

    /// Stays at the same place in the list, whatever the pointer is over.
    private func pressSelected(delete isDeleting: Bool) {
        guard !view.isEditing, let index = view.list.selected else { return }
        let row = view.list.rows[index]
        if isDeleting {
            delete(row)
            view.list.showSelection()
        } else {
            copy(row)
        }
    }

    private func copy(_ row: RowView) {
        pasteboard.clearContents()
        guard pasteboard.setString(row.entry.text, forType: .string) else {
            NSSound.beep()
            return
        }
        row.isCopied = true
        announce("Copied")
        onCopy()
        let closing = DispatchWorkItem { [weak self] in self?.close() }
        pendingClose?.cancel()
        pendingClose = closing
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14, execute: closing)
    }

    private func delete(_ row: RowView) {
        store.delete(row.entry.id)
        if store.entries.isEmpty { view.list.isDeleting = false }
        refresh()
        announce(store.saveError == nil ? "Deleted" : "Couldn't save")
    }

    /// Has VoiceOver say what the panel only shows.
    private func announce(_ text: String) {
        NSAccessibility.post(
            element: NSApplication.shared, notification: .announcementRequested,
            userInfo: [
                .announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue,
            ])
    }

    @objc private func newPressed() {
        if view.isEditing {
            view.editor.isEmpty ? endEditing() : save(view.editor.textView.string)
            return
        }
        guard !store.isFull else {
            NSSound.beep()
            announce("Full. Delete one to add another.")
            return
        }
        view.list.isDeleting = false
        view.list.select(nil)
        view.isEditing = true
        refresh()
        panel.makeFirstResponder(view.editor.textView)
    }

    @objc private func deletePressed() {
        guard !store.entries.isEmpty, !view.isEditing else { return }
        view.list.isDeleting.toggle()
        refresh()
    }

    private func save(_ text: String) {
        switch store.add(text) {
        case .added, .movedToTop, .empty: endEditing()
        case .full: NSSound.beep()
        }
        if store.saveError != nil { announce("Couldn't save") }
    }

    private func endEditing() {
        view.editor.clear()
        view.isEditing = false
        refresh()
        panel.makeFirstResponder(view)
    }

    // MARK: Keyboard

    /// A menu bar app has no Edit menu, so the usual shortcuts are routed here.
    private func handleKeyEquivalent(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
        guard flags == .command || flags == [.command, .shift] else { return false }
        let isTyping = panel.firstResponder === view.editor.textView
        var key = event.charactersIgnoringModifiers?.lowercased()
        // Layouts such as Russian or Hebrew only have these letters while Command is down.
        if key?.allSatisfy(\.isASCII) == false {
            key = event.characters(byApplyingModifiers: .command)?.lowercased()
        }
        if flags == [.command, .shift] {
            guard key == "z", isTyping else { return false }
            return NSApp.sendAction(Selector(("redo:")), to: nil, from: nil)
        }
        switch key {
        case "n": newPressed()
        case "w": close()
        case "z" where !isTyping:
            if !store.canUndoDelete { NSSound.beep() }
            store.undoDelete()
            refresh()
        case "z": return NSApp.sendAction(Selector(("undo:")), to: nil, from: nil)
        // Plain Backspace is too easy to hit by accident to delete an entry.
        case "\u{7F}" where !isTyping && !event.isARepeat:
            pressSelected(delete: true)
        case "x" where isTyping: view.editor.textView.cut(nil)
        case "c" where isTyping: view.editor.textView.copy(nil)
        case "v" where isTyping: view.editor.textView.pasteAsPlainText(nil)
        case "a" where isTyping: view.editor.textView.selectAll(nil)
        case "\r" where isTyping: save(view.editor.textView.string)
        default: return false
        }
        return true
    }

    private func handleKeyDown(_ event: NSEvent) -> Bool {
        let list = view.list
        switch event.specialKey {
        case .downArrow: list.moveSelection(by: 1)
        case .upArrow: list.moveSelection(by: -1)
        case .carriageReturn, .enter: pressSelected(delete: list.isDeleting)
        default:
            guard event.keyCode == 53 else { return false }  // Escape
            if list.isDeleting { deletePressed() } else { close() }
        }
        return true
    }
}
