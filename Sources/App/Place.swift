import Carbon

/// Where Tuck keeps its things. `TUCK_TEST` names a folder for a try that touches nothing of the user's:
/// a clipboard of its own, no window in sight, no shortcut unless its settings name one, and the login items left alone.
enum Place {
    static let name = "Tuck 2"
    static let test = variable("TUCK_TEST")
    static let isHidden = test != nil && variable("TUCK_SHOW") == nil
    private static let support = NSHomeDirectory() + "/Library/Application Support/"
    static let home = test ?? support + name
    static let store = Store(home: home, old: test == nil ? support + "Tuck/entries.json" : variable("TUCK_OLD"))
    static let clipboard = test == nil ? nil : variable("TUCK_CLIPBOARD") ?? "tuck-test"
    /// Seconds after closing the panel until Tuck shrinks again.
    static let patience = test == nil ? 300 : variable("TUCK_PATIENCE").flatMap(Double.init) ?? 300

    /// The shortcut to listen to. A try has none unless its settings name one.
    static func shortcut(_ settings: Settings) -> Shortcut? { settings.shortcut ?? (test == nil ? .usual : nil) }

    static func variable(_ name: String) -> String? { getenv(name).map { String(cString: $0) } }
}

/// The settings that Tuck itself keeps.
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

    /// Copies a text. It is marked as private, so that clipboard managers don't keep it: it is one key away anyway.
    static func put(_ text: String) throws {
        let item = PasteboardItemID(bitPattern: 1)!, text = Data(text.utf8)
        guard let board, PasteboardClear(board) == noErr,
              PasteboardPutItemFlavor(board, item, "public.utf8-plain-text" as CFString, text as CFData, []) == noErr,
              PasteboardPutItemFlavor(board, item, "org.nspasteboard.ConcealedType" as CFString, Data() as CFData, []) == noErr
        else { throw Trouble(code: "clipboard", say: "macOS didn’t take the text. Try again.") }
    }
}
