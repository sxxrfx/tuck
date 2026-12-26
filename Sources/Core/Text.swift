extension String {
    /// What is kept of a text: no blank lines around it and no spaces after it. Text of several lines keeps the first line's indentation.
    var tidy: String {
        guard let first = firstIndex(where: { !$0.isWhitespace }), let last = lastIndex(where: { !$0.isWhitespace }) else { return "" }
        let kept = self[...last]
        guard kept[first...].contains(where: \.isNewline) else { return String(kept[first...]) }
        let start = kept[..<first].lastIndex(where: \.isNewline).map(index(after:)) ?? startIndex
        return String(kept[start...])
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
