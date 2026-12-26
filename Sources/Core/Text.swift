private extension Character {
    /// Swift also calls a space that carries an accent whitespace.
    var isBlank: Bool { unicodeScalars.allSatisfy(\.properties.isWhitespace) }
}

extension String {
    /// What is kept of a text: no blank lines around it and no spaces after it. Text of several lines keeps the first line's indentation.
    var tidy: String {
        guard let first = firstIndex(where: { !$0.isBlank }), let last = lastIndex(where: { !$0.isBlank }) else { return "" }
        guard first != startIndex, self[first...last].contains(where: \.isNewline) else { return String(self[first...last]) }
        let start = self[..<first].lastIndex(where: \.isNewline).map(index(after:)) ?? startIndex
        return String(self[start...last])
    }

    /// The beginning of a text on one line.
    func brief(_ length: Int) -> String {
        let line = prefix(length * 4).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return line.count > length ? line.prefix(length) + "…" : line
    }

    /// A link without the part that every link starts with.
    var plain: Substring {
        for start in ["https://www.", "http://www.", "https://", "http://"] where hasPrefix(start) && count > start.count { return dropFirst(start.count) }
        return self[...]
    }

    /// Swift calls "é" written in two ways the same text. To a saved text they are two.
    func isExactly(_ other: String) -> Bool { utf8.elementsEqual(other.utf8) }
}
