import CoreGraphics

/// The lines everything in the panel sits on.
enum Metrics {
    static let width: CGFloat = 320
    /// Where rows, the editor and the buttons start and end.
    static let box: CGFloat = 8
    /// Where text starts.
    static let text: CGFloat = 20
    static let button: CGFloat = 28
    static let header: CGFloat = 44
    /// Enough for the editor, so opening it never resizes the panel.
    static let minBody: CGFloat = 112
}
