import AppKit
import TuckCore

/// The rows, with one selection shared by the mouse and the arrow keys.
@MainActor
final class ListView: NSView {
    var onPress: (RowView) -> Void = { _ in }
    private(set) var rows: [RowView] = []
    private(set) var selected: Int?

    var isDeleting = false {
        didSet { for row in rows { row.isDeleting = isDeleting } }
    }

    var contentHeight: CGFloat {
        rows.isEmpty ? 0 : CGFloat(rows.count) * RowView.height + Metrics.box
    }

    override var isFlipped: Bool { true }

    func show(_ entries: [Entry]) {
        let existing = Dictionary(uniqueKeysWithValues: rows.map { ($0.entry.id, $0) })
        let next = entries.map { entry in
            existing[entry.id] ?? {
                let row = RowView(entry: entry)
                row.isDeleting = isDeleting
                row.onPress = { [weak self, unowned row] in self?.onPress(row) }
                addSubview(row)
                return row
            }()
        }
        let kept = Set(entries.map(\.id))
        for row in rows where !kept.contains(row.entry.id) { row.removeFromSuperview() }
        rows = next
        select(selected.flatMap { rows.isEmpty ? nil : min($0, rows.count - 1) })
        needsLayout = true
    }

    func select(_ index: Int?) {
        selected = index
        for (i, row) in rows.enumerated() { row.isSelected = i == index }
    }

    func moveSelection(by step: Int) {
        guard !rows.isEmpty else { return }
        let start = step > 0 ? -1 : rows.count
        let index = min(max((selected ?? start) + step, 0), rows.count - 1)
        select(index)
        showSelection()
    }

    /// Scrolls to the selected row and tells VoiceOver to read it.
    func showSelection() {
        guard let selected else { return }
        scrollToVisible(rows[selected].frame)
        NSAccessibility.post(element: rows[selected], notification: .focusedUIElementChanged)
    }

    /// Selects whatever row is under the pointer, for when rows move beneath it.
    func selectUnderPointer() {
        guard let window else { return }
        let point = convert(window.mouseLocationOutsideOfEventStream, from: nil)
        select(visibleRect.contains(point) ? index(at: point) : nil)
    }

    private func index(at point: NSPoint) -> Int? {
        rows.firstIndex { $0.frame.contains(point) }
    }

    override func layout() {
        super.layout()
        let width = bounds.width - Metrics.box * 2
        for (i, row) in rows.enumerated() {
            row.frame = NSRect(
                x: Metrics.box, y: CGFloat(i) * RowView.height, width: width, height: RowView.height)
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(
            rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self))
    }

    override func mouseMoved(with event: NSEvent) {
        select(index(at: convert(event.locationInWindow, from: nil)))
    }

    override func mouseExited(with event: NSEvent) { select(nil) }

    override func scrollWheel(with event: NSEvent) {
        super.scrollWheel(with: event)
        selectUnderPointer()
    }
}
