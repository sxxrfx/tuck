struct Shortcut: Codable, Equatable {
    static let command = 256, shift = 512, option = 2048, control = 4096
    static let usual = Shortcut(code: 17, held: option)
    var code: Int, held: Int

    var name: String { "\(held & Self.control != 0 ? "⌃" : "")\(held & Self.option != 0 ? "⌥" : "")\(held & Self.shift != 0 ? "⇧" : "")\(held & Self.command != 0 ? "⌘" : "")\(Letters.name(code))" }

    var isUsable: Bool { 0...127 ~= code && held & ~(Self.command | Self.shift | Self.option | Self.control) == 0 && (held & ~Self.shift != 0 || Letters.functions.contains(code)) }

    var types: String? {
        guard held & (Self.command | Self.control) == 0, let text = Keyboard.typed(code, held: held), !text.isEmpty, text.unicodeScalars.allSatisfy({ $0.value > 32 }) else { return nil }
        return text
    }
}

enum Letters {
    static func on(_ key: Key) -> String { printed(key.code) ?? key.name }

    /// A keyboard prints the large letter, which only the layout knows: in Turkish i and ı have two. It prints a digit also where that needs ⇧, as in French.
    private static func printed(_ code: Int) -> String? {
        guard let plain = Keyboard.typed(code, held: 0), let shifted = Keyboard.typed(code, held: Shortcut.shift), !plain.isEmpty else { return nil }
        return shifted.first?.isUppercase == true || shifted.first?.isNumber == true && plain.first?.isNumber != true ? shifted : plain.uppercased()
    }

    /// F1 to F20, as macOS numbers them.
    static let functions = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111, 105, 107, 113, 106, 64, 79, 80, 90]
    private static let others = [49: "Space", 36: "↩", 48: "⇥", 51: "⌫", 117: "⌦", 123: "←", 124: "→", 126: "↑", 125: "↓"]

    static func name(_ code: Int) -> String {
        if let number = functions.firstIndex(of: code) { return "F\(number + 1)" }
        return others[code] ?? printed(code) ?? Key(code: code)?.name ?? "key \(code)"
    }
}
