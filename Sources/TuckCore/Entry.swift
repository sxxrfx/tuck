import Foundation

public struct Entry: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let text: String

    public init(id: UUID = UUID(), text: String) {
        self.id = id
        self.text = text
    }

    /// The text on one line, short enough to lay out cheaply.
    public var preview: String {
        text.prefix(300).split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}
