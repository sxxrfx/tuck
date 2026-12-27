import AppKit
import Carbon
import ServiceManagement

typealias Disk = MacDisk

enum Place {
    static let name = "Tuck 2"
    static let test = variable("TUCK_TEST")
    static let isHidden = test != nil && variable("TUCK_SHOW") == nil
    private static let support = NSHomeDirectory() + "/Library/Application Support/"
    static let home = test ?? support + name
    static let process = getpid()
    static let store = Store(home: home, old: test == nil ? support + "Tuck/entries.json" : variable("TUCK_OLD"))
    static let clipboard = test == nil ? nil : variable("TUCK_CLIPBOARD") ?? "tuck-test"
    static let patience = test == nil ? 300 : variable("TUCK_PATIENCE").flatMap(Double.init) ?? 300

    /// How many seconds a command waits for the Tuck that runs.
    static let hearing = test == nil ? 10 : variable("TUCK_HEARING").flatMap(Int.init) ?? 10

    static func shortcut(_ settings: Settings) -> Shortcut? { settings.shortcut ?? (test == nil ? .usual : nil) }

    static var folder: String { FileManager.default.currentDirectoryPath }
    static func input() -> Data { FileHandle.standardInput.readDataToEndOfFile() }

    /// False in a test, which must not open Finder.
    static func show(_ path: String) -> Bool {
        guard test == nil else { return false }
        NSWorkspace.shared.selectFile(path, inFileViewerRootedAtPath: store.home)
        return true
    }

    static func variable(_ name: String) -> String? { getenv(name).map { String(cString: $0) } }
}

enum Clipboard {
    /// Kept, because macOS empties a named clipboard when its last holder lets go.
    private static let board: Pasteboard? = {
        var board: Pasteboard?
        return PasteboardCreate(Place.clipboard.map { $0 as CFString } ?? kPasteboardClipboard as CFString, &board) == noErr ? board : nil
    }()

    /// The mark comes first. A program that watches the clipboard sees each step, and would keep a text that isn't marked yet.
    static func put(_ text: String) throws {
        let item = PasteboardItemID(bitPattern: 1)!, text = Data(text.utf8)
        guard let board, PasteboardClear(board) == noErr,
              PasteboardPutItemFlavor(board, item, "org.nspasteboard.ConcealedType" as CFString, Data() as CFData, []) == noErr,
              PasteboardPutItemFlavor(board, item, "public.utf8-plain-text" as CFString, text as CFData, []) == noErr
        else { throw Trouble(code: "clipboard", say: "macOS didn’t take the text. Try again.") }
    }
}

enum Copied {
    static let board = Place.clipboard.map { NSPasteboard(name: .init($0)) } ?? .general
    private static var isPrivate: Bool { board.types?.contains(.init("org.nspasteboard.ConcealedType")) == true }

    static var isOpen: Bool { Place.clipboard != nil || board.accessBehavior == .alwaysAllow }
    static var isThere: Bool { !isPrivate && board.availableType(from: [.string]) != nil }
    static var text: String? { isThere ? board.string(forType: .string).map(\.tidy).flatMap { $0.isEmpty ? nil : $0 } : nil }
}

enum Login {
    private static let pretended = Place.home + "/login"
    static var isOn: Bool { Place.test == nil ? SMAppService.mainApp.status == .enabled : access(pretended, F_OK) == 0 }
    static func set(_ on: Bool) throws {
        guard Place.test == nil else {
            unlink(pretended)
            return try on ? Files.write("", to: pretended) : ()
        }
        do { try on ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister() }
        catch { throw Trouble(code: "login", say: "macOS didn’t allow it. Look under Login Items in System Settings.") }
    }
}
