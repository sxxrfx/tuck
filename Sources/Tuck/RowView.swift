import AppKit
import TuckCore

@MainActor
final class RowView: NSView {
    static let height: CGFloat = 34

    let entry: Entry
    var onPress: () -> Void = {}
    var isSelected = false { didSet { if isSelected != oldValue { needsDisplay = true } } }
    var isDeleting = false { didSet { updateMark() } }
    var isCopied = false { didSet { updateMark() } }

    private let label: NSTextField
    /// Shows delete and copied. Its space is always reserved, so the text never moves.
    private let mark = NSImageView()

    init(entry: Entry) {
        self.entry = entry
        label = NSTextField(labelWithString: entry.preview)
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 10
        layer?.cornerCurve = .continuous
        label.font = .systemFont(ofSize: 13)
        label.lineBreakMode = .byTruncatingTail
        label.maximumNumberOfLines = 1
        mark.imageScaling = .scaleNone
        addSubview(label)
        addSubview(mark)
        toolTip = String(entry.text.prefix(1000))
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        updateMark()
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    private func updateMark() {
        mark.image = isCopied ? Glyph.copied : isDeleting ? Glyph.remove : nil
        mark.contentTintColor = isCopied ? .systemGreen : .systemRed
        setAccessibilityLabel("\(isDeleting ? "Delete" : "Copy") \(entry.preview)")
    }

    override func layout() {
        super.layout()
        let height = label.intrinsicContentSize.height
        // A label insets its text by 2, so it starts 2 before the shared text line.
        let x = Metrics.text - Metrics.box - 2
        let side = Metrics.button
        label.frame = NSRect(
            x: x, y: (bounds.height - height) / 2, width: bounds.width - x - side - 4, height: height)
        mark.frame = NSRect(x: bounds.width - side, y: 0, width: side, height: bounds.height)
    }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        let color = isSelected ? NSColor.labelColor.withAlphaComponent(0.1) : .clear
        layer?.backgroundColor = color.cgColor
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { super.hitTest(point) == nil ? nil : self }
    override func mouseDown(with event: NSEvent) { onPress() }
    override func accessibilityPerformPress() -> Bool {
        onPress()
        return true
    }
}
