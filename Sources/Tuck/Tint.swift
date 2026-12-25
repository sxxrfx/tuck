import AppKit

/// The panel's own colors. Each one gets stronger when Increase Contrast is on.
@MainActor
enum Tint {
    /// Text that supports the entries: the count, the placeholder and the key hints.
    static let quiet = color { $0 ? .labelColor : .labelColor.withAlphaComponent(0.6) }
    /// Plain system red is too light for small text on a light panel.
    static let problem = NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? .systemRed : .systemRed.blended(withFraction: 0.25, of: .black) ?? .systemRed
    }
    static let selection = color { .labelColor.withAlphaComponent($0 ? 0.25 : 0.1) }
    static let selectionBorder = color { $0 ? .labelColor : .clear }
    static let field = color { .labelColor.withAlphaComponent($0 ? 0.12 : 0.07) }
    static let fieldBorder = color { $0 ? .labelColor : .clear }

    private static func color(_ pick: @escaping @Sendable (_ highContrast: Bool) -> NSColor) -> NSColor {
        NSColor(name: nil) { _ in pick(NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast) }
    }
}
