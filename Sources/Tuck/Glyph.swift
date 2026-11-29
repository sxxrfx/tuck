import AppKit

@MainActor
enum Glyph {
    /// A pocket with a card tucked into it.
    static let pocket: NSImage = {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            NSColor.black.setFill()
            NSBezierPath(
                roundedRect: NSRect(x: 4, y: 8, width: 10, height: 9), xRadius: 2, yRadius: 2
            ).fill()

            let pocket = NSBezierPath()
            pocket.move(to: NSPoint(x: 1.5, y: 12.5))
            pocket.line(to: NSPoint(x: 5.5, y: 12.5))
            pocket.curve(
                to: NSPoint(x: 12.5, y: 12.5), controlPoint1: NSPoint(x: 6.5, y: 9.2),
                controlPoint2: NSPoint(x: 11.5, y: 9.2))
            pocket.line(to: NSPoint(x: 16.5, y: 12.5))
            pocket.line(to: NSPoint(x: 16.5, y: 5))
            pocket.appendArc(
                withCenter: NSPoint(x: 12.5, y: 5), radius: 4, startAngle: 0, endAngle: 270,
                clockwise: true)
            pocket.appendArc(
                withCenter: NSPoint(x: 5.5, y: 5), radius: 4, startAngle: 270, endAngle: 180,
                clockwise: true)
            pocket.close()
            // Cut a gap around the pocket so the card reads as a separate shape.
            NSGraphicsContext.current?.compositingOperation = .clear
            pocket.lineWidth = 2
            pocket.stroke()
            NSGraphicsContext.current?.compositingOperation = .sourceOver
            pocket.fill()
            return true
        }
        image.isTemplate = true
        return image
    }()

    static func symbol(
        _ name: String, size: CGFloat, weight: NSFont.Weight = .regular
    ) -> NSImage {
        let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(.init(pointSize: size, weight: weight)) ?? NSImage()
        image.isTemplate = true
        return image
    }

    static let new = symbol("plus", size: 13, weight: .medium)
    static let trash = symbol("trash", size: 13, weight: .medium)
    static let done = symbol("checkmark", size: 13, weight: .medium)
    static let remove = symbol("minus.circle.fill", size: 15)
    static let copied = symbol("checkmark", size: 12, weight: .bold)
}
