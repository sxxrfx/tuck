import Carbon

enum Place {
    static let name = "Tuck 2"
    static let test = variable("TUCK_TEST")
    static let isHidden = test != nil && variable("TUCK_SHOW") == nil
    private static let support = NSHomeDirectory() + "/Library/Application Support/"
    static let home = test ?? support + name
    static let store = Store(home: home, old: test == nil ? support + "Tuck/entries.json" : variable("TUCK_OLD"))
    static let clipboard = test == nil ? nil : variable("TUCK_CLIPBOARD") ?? "tuck-test"
    static let patience = test == nil ? 300 : variable("TUCK_PATIENCE").flatMap(Double.init) ?? 300

    static func shortcut(_ settings: Settings) -> Shortcut? { settings.shortcut ?? (test == nil ? .usual : nil) }

    static func variable(_ name: String) -> String? { getenv(name).map { String(cString: $0) } }
}

struct Settings: Codable, Equatable {
    var shortcut: Shortcut?
    var pocket = false

    private static let path = Place.home + "/settings.json"
    static var now: Settings {
        guard let text = try? Files.read(path), var settings = try? JSONDecoder().decode(Settings.self, from: Data(text.utf8)) else { return Settings() }
        if settings.shortcut?.isUsable == false { settings.shortcut = nil }
        return settings
    }
    func save() throws {
        let new = "\(Self.path).\(getpid())"
        try Files.write(String(decoding: JSONEncoder().encode(self), as: UTF8.self), to: new)
        guard rename(new, Self.path) == 0 else { throw Trouble.disk() }
    }
}

enum Clipboard {
    /// Kept, because macOS empties a named clipboard when its last holder lets go.
    private static let board: Pasteboard? = {
        var board: Pasteboard?
        return PasteboardCreate(Place.clipboard.map { $0 as CFString } ?? kPasteboardClipboard as CFString, &board) == noErr ? board : nil
    }()

    static func put(_ text: String) throws {
        let item = PasteboardItemID(bitPattern: 1)!, text = Data(text.utf8)
        guard let board, PasteboardClear(board) == noErr,
              PasteboardPutItemFlavor(board, item, "public.utf8-plain-text" as CFString, text as CFData, []) == noErr,
              PasteboardPutItemFlavor(board, item, "org.nspasteboard.ConcealedType" as CFString, Data() as CFData, []) == noErr
        else { throw Trouble(code: "clipboard", say: "macOS didn’t take the text. Try again.") }
    }
}
