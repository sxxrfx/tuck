import AppKit
import TuckCore

/// Everything inside the glass: New and Delete on top, and the list or the editor below.
/// The list and the editor share one area, so switching between them moves nothing.
@MainActor
final class PanelView: NSView {
    let list = ListView()
    let editor = EditorView()
    let newButton = PanelView.button()
    let deleteButton = PanelView.button()
    var isEditing = false

    private let count = NSTextField(labelWithString: "")
    private let empty = NSTextField(labelWithString: "")
    private let scroll = NSScrollView()

    override init(frame: NSRect) {
        super.init(frame: frame)
        count.font = .monospacedDigitSystemFont(ofSize: 13, weight: .medium)
        empty.textColor = Tint.quiet
        empty.alignment = .center
        scroll.drawsBackground = false
        scroll.scrollerStyle = .overlay
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.verticalScrollElasticity = .none
        scroll.automaticallyAdjustsContentInsets = false
        scroll.documentView = list
        for view in [count, newButton, deleteButton, editor, empty, scroll] { addSubview(view) }
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    private static func button() -> NSButton {
        let button = PanelButton(title: "", target: nil, action: nil)
        button.imagePosition = .imageOnly
        button.bezelStyle = .glass
        button.borderShape = .circle
        button.refusesFirstResponder = true
        return button
    }

    func update(_ store: Store) {
        let entries = store.entries, isFull = store.isFull, saveError = store.saveError
        list.show(entries)
        let total = "\(entries.count)/\(Store.limit)"
        count.stringValue = saveError != nil ? "Couldn't save" : isFull ? "\(total) · Full" : total
        count.textColor = saveError == nil ? Tint.quiet : Tint.problem
        count.toolTip = saveError?.localizedDescription
        count.setAccessibilityLabel(
            saveError == nil ? "\(entries.count) of \(Store.limit) entries" : "Couldn't save")

        empty.stringValue = store.loadError == nil
            ? "Nothing here yet. Press + to add text."
            : "Couldn't read your saved entries.\nThe file is still in Tuck's folder."
        empty.toolTip = store.loadError?.localizedDescription

        newButton.image = isEditing ? Glyph.done : Glyph.new
        newButton.isEnabled = !isFull || isEditing
        newButton.toolTip = isEditing ? "Save"
            : isFull ? "Full. Delete one to add another." : "New (⌘N)"
        newButton.setAccessibilityLabel(isEditing ? "Save" : "New")

        deleteButton.image = list.isDeleting ? Glyph.done : Glyph.trash
        deleteButton.isEnabled = !entries.isEmpty && !isEditing
        deleteButton.toolTip = list.isDeleting ? "Done" : "Delete (⌘Z undoes)"
        deleteButton.setAccessibilityLabel(list.isDeleting ? "Done" : "Delete")

        editor.isHidden = !isEditing
        scroll.isHidden = isEditing
        empty.isHidden = isEditing || !entries.isEmpty
        needsLayout = true
    }

    func scrollToTop() { list.scroll(.zero) }

    var fittingHeight: CGFloat { Metrics.header + max(list.contentHeight, Metrics.minBody) }

    override var isFlipped: Bool { true }
    /// Not while writing: a click beside the editor would take the keyboard away from it.
    override var acceptsFirstResponder: Bool { !isEditing }
    override var accessibilityFocusedUIElement: Any? {
        let row = MainActor.assumeIsolated {
            isEditing ? nil : list.selected.map { list.rows[$0] }
        }
        return row ?? super.accessibilityFocusedUIElement
    }

    override func layout() {
        super.layout()
        let box = Metrics.box
        let side = Metrics.button
        let trailing = bounds.width - box
        let top = (Metrics.header - side) / 2
        deleteButton.frame = NSRect(x: trailing - side, y: top, width: side, height: side)
        newButton.frame = NSRect(
            x: deleteButton.frame.minX - 8 - side, y: top, width: side, height: side)

        let line = count.intrinsicContentSize.height
        count.frame = NSRect(
            x: Metrics.text - 2, y: (Metrics.header - line) / 2, width: 160, height: line)

        let body = NSRect(
            x: 0, y: Metrics.header, width: bounds.width,
            height: max(0, bounds.height - Metrics.header))
        scroll.frame = body
        list.setFrameSize(NSSize(width: body.width, height: list.contentHeight))
        list.layoutSubtreeIfNeeded()
        editor.frame = NSRect(
            x: box, y: body.minY, width: body.width - box * 2, height: max(0, body.height - box))
        let text = empty.intrinsicContentSize.height
        empty.frame = NSRect(
            x: 0, y: body.midY - text / 2 - box / 2, width: body.width, height: text)
    }
}

/// A button that works on the first click, before its window is key.
private final class PanelButton: NSButton {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
