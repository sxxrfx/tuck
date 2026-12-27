import Foundation

// What macOS is to Tuck, as the tests hand it in. Everything under Sources/Core sees only this.

enum Place {
    static var home = "/t", process: Int32 = 7, folder = "/here", typed = Data(), shown: String?, opensFinder = false
    static var store = Store(home: "/t", old: "/old")
    static func shortcut(_ settings: Settings) -> Shortcut? { settings.shortcut ?? .usual }
    static func input() -> Data { typed }
    static func show(_ path: String) -> Bool { shown = path; return opensFinder }
}

enum Clipboard {
    static var text: String?, isPrivate = false, isBroken = false
    static func put(_ new: String) throws {
        if isBroken { throw Trouble(code: "clipboard", say: "macOS didn’t take the text. Try again.") }
        (text, isPrivate) = (new, true)
    }
}

enum Copied {
    static var isOpen = true
    static var isThere: Bool { Clipboard.text != nil && !Clipboard.isPrivate }
    static var text: String? { isThere ? Clipboard.text.map(\.tidy).flatMap { $0.isEmpty ? nil : $0 } : nil }
}

enum Login {
    static var isOn = false, isRefused = false
    static func set(_ on: Bool) throws {
        if isRefused { throw Trouble(code: "login", say: "macOS didn’t allow it. Look under Login Items in System Settings.") }
        isOn = on
    }
}

enum Hotkeys {
    static var listening: Shortcut?
    static func listen(to shortcut: Shortcut?) { listening = shortcut }
}

extension Shortcut {
    static var taken: [Shortcut] = []
    /// As on a Mac, Tuck's own shortcut looks like another app's as long as Tuck listens to it.
    var isTaken: Bool { Shortcut.taken.contains(self) || Hotkeys.listening == self }
}

enum Door {
    static var reply = Reply.closed, asked: [[String]] = []
    static func ask(_ words: [String]) -> Reply { asked.append(words); return reply }
}

/// The keys that matter of some keyboards, as macOS gives them: plain, and with ⇧.
enum Keyboard {
    static let american: [Int: (String, String)] = {
        var all = [Int: (String, String)]()
        for (index, code) in Key.codes.enumerated() { all[code] = index < 5 ? (Key.names[index], ["!", "@", "#", "$", "%"][index]) : (Key.names[index].lowercased(), Key.names[index]) }
        for (code, plain) in [(16, "y"), (32, "u"), (34, "i"), (31, "o"), (35, "p"), (4, "h"), (38, "j"), (40, "k"), (37, "l"), (45, "n"), (46, "m")] { all[code] = (plain, plain.uppercased()) }
        return all
    }()
    static func with(_ other: [Int: (String, String)]) -> [Int: (String, String)] { american.merging(other) { $1 } }
    static let french = with([18: ("&", "1"), 19: ("é", "2"), 20: ("\"", "3"), 21: ("'", "4"), 23: ("(", "5"), 12: ("a", "A"), 13: ("z", "Z"), 0: ("q", "Q"), 6: ("w", "W")])
    static let german = with([6: ("y", "Y"), 16: ("z", "Z")])
    static let dvorak = with([12: ("'", "\""), 13: (",", "<"), 14: (".", ">"), 15: ("p", "P"), 17: ("y", "Y"), 1: ("o", "O")])
    static let turkish = with([15: ("ı", "I"), 1: ("i", "İ")])

    static var layout = american
    static func typed(_ code: Int, held: Int) -> String? {
        guard held & ~(Shortcut.shift | Shortcut.option) == 0, let (plain, shifted) = layout[code] else { return code == 49 ? " " : nil }
        if held & Shortcut.option != 0 { return [17: "†", 14: ""][code] ?? "ø" }
        return held & Shortcut.shift != 0 ? shifted : plain
    }
}

/// Puts everything back as it is on a Mac where Tuck was never started.
func fresh(old: [String]? = nil, _ texts: [String: String] = [:]) {
    var disk = Contents()
    if let old { disk["/old"] = Contents.Node(bytes: Array(json(old).utf8)) }
    if !texts.isEmpty {
        for folder in ["/t", "/t/keys"] { disk[folder] = Contents.Node(isFolder: true, changed: Disk.now) }
        for (key, text) in texts { disk["/t/keys/\(key).txt"] = Contents.Node(bytes: Array(text.utf8), changed: Disk.now) }
    }
    Disk.use(disk)
    Disk.keepsStates = false
    (Place.typed, Place.shown, Place.opensFinder) = (Data(), nil, false)
    (Clipboard.text, Clipboard.isPrivate, Clipboard.isBroken, Copied.isOpen) = (nil, false, false, true)
    (Login.isOn, Login.isRefused, Hotkeys.listening, Shortcut.taken) = (false, false, nil, [])
    (Door.reply, Door.asked, Keyboard.layout) = (.closed, [], Keyboard.american)
}
func json(_ texts: [String]) -> String { String(decoding: try! JSONEncoder().encode(texts.map { ["text": $0] }), as: UTF8.self) }
/// What is in a key's file.
func file(_ key: String) -> String? { Disk.it.text("/t/keys/\(key).txt") }
