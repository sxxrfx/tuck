import AppKit

/// The text field for a new entry. Return saves, Shift-Return adds a line, Escape cancels.
@MainActor
final class EditorView: NSView, NSTextViewDelegate {
    var onSave: (String) -> Void = { _ in }
    var onCancel: () -> Void = {}

    let textView: NSTextView
    private let scroll = NSTextView.scrollablePlainDocumentContentTextView()
    private let placeholder = NSTextField(labelWithString: "Paste or type…")
    private let hint = NSTextField(labelWithString: "↩ Save   ⇧↩ New line   esc Cancel")

    override init(frame: NSRect) {
        textView = scroll.documentView as! NSTextView
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 12
        layer?.cornerCurve = .continuous

        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.scrollerStyle = .overlay
        scroll.autohidesScrollers = true
        textView.delegate = self
        textView.drawsBackground = false
        textView.isRichText = false
        textView.allowsUndo = true
        textView.font = .systemFont(ofSize: 13)
        textView.textColor = .labelColor
        textView.textContainerInset = NSSize(width: Metrics.text - Metrics.box - 5, height: 8)
        // Prompts and links have to come back exactly as they went in.
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isContinuousSpellCheckingEnabled = false
        textView.smartInsertDeleteEnabled = false
        textView.setAccessibilityLabel("New entry")

        placeholder.font = textView.font
        placeholder.textColor = Tint.quiet
        hint.font = .systemFont(ofSize: 11)
        hint.textColor = Tint.quiet
        addSubview(scroll)
        addSubview(placeholder)
        addSubview(hint)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    var isEmpty: Bool {
        textView.string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func clear() {
        textView.string = ""
        textView.undoManager?.removeAllActions(withTarget: textView)
        textDidChange(Notification(name: NSText.didChangeNotification))
    }

    override var isFlipped: Bool { true }

    override func layout() {
        super.layout()
        scroll.frame = NSRect(x: 0, y: 0, width: bounds.width, height: bounds.height - 22)
        let x = Metrics.text - Metrics.box - 2
        placeholder.frame = NSRect(x: x, y: 8, width: bounds.width - x * 2, height: 16)
        hint.frame = NSRect(x: x, y: bounds.height - 21, width: bounds.width - x * 2, height: 14)
    }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        layer?.backgroundColor = Tint.field.cgColor
        layer?.borderColor = Tint.fieldBorder.cgColor
        layer?.borderWidth = 1
    }

    func textDidChange(_ notification: Notification) {
        placeholder.isHidden = !textView.string.isEmpty
    }

    func textView(_ textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        switch selector {
        case #selector(NSResponder.insertNewline):
            if NSApp.currentEvent?.modifierFlags.contains(.shift) == true {
                textView.insertText("\n", replacementRange: textView.selectedRange())
            } else {
                onSave(textView.string)
            }
        case #selector(NSResponder.cancelOperation):
            onCancel()
        default:
            return false
        }
        return true
    }
}
