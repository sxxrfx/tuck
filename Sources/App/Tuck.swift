import AppKit
import ServiceManagement

/// What the panel shows and everything a person can do in it. The panel's keys, its buttons, VoiceOver and the command line all end here.
final class Tuck {
    enum Held: Equatable {
        case empty, text(String), unreadable
        static func == (a: Held, b: Held) -> Bool {
            switch (a, b) { case (.empty, .empty), (.unreadable, .unreadable): true; case (.text(let a), .text(let b)): a.isExactly(b); default: false }
        }
    }
    enum Screen: Equatable { case keys, moving(Key, String), editing(Key, over: String?), settings, unreadable }
    /// With `more`, the first line is shown large.
    struct Note: Equatable { var text = "", more: String?, isBad = false, canUndo = false }

    private(set) var screen = Screen.keys
    private(set) var held = [Held](repeating: .empty, count: Key.all.count)
    private(set) var letters = Key.names
    private(set) var note = Note()
    private(set) var copied: Key?
    /// While it waits for the new keys, the old ones are let go, so that they can be pressed too.
    private(set) var isRecording = false { didSet { if isRecording != oldValue { Hotkeys.listen(to: isRecording ? nil : Place.shortcut(settings)) } } }
    private(set) var missing = 0
    private(set) var settings = Settings.now
    private(set) var draft = ""

    /// Called after anything changed that the panel shows.
    var changed: () -> Void = {}
    /// Called when a text is on the clipboard, and when the panel should go.
    var isCopied: () -> Void = {}, isOver: () -> Void = {}

    private let store = Place.store
    var shortcut: Shortcut { settings.shortcut ?? .usual }
    /// Whether closing would lose something that was typed.
    var isUnfinished: Bool { if case .editing(_, let over) = screen { !draft.tidy.isExactly(over ?? "") } else { false } }

    var screenName: String {
        switch screen { case .keys: "keys"; case .moving: "moving"; case .editing: "editing"; case .settings: "settings"; case .unreadable: "unreadable" }
    }

    // MARK: Opening

    /// `byShortcut` is false when the person had to find another way in, so something may be wrong with the shortcut.
    func open(byShortcut: Bool, copied key: Key?) {
        copied = key
        settings = .now
        letters = Key.all.map(Letters.on)
        note = Note()
        if !isUnfinished { screen = .keys }
        do {
            if let arrival = try store.open() { welcome(arrival) }
        } catch let trouble as Trouble where trouble.code == "old" { screen = .unreadable }
        catch { complain(error) }
        if !byShortcut, note.text.isEmpty, isTaken(shortcut) { note = Note(text: "\(shortcut.name) belongs to another app. Choose another shortcut in Settings.", isBad: true) }
        look()
    }

    /// Reads the keys again. Also called when their folder changed.
    func look() {
        held = Key.all.map { key in
            do { return try store.read(key).map(Held.text) ?? .empty } catch { return .unreadable }
        }
        changed()
    }

    private func welcome(_ arrival: Store.Arrival) {
        guard arrival.brought > 0 else { return }
        note.text = arrival.brought == 1 ? "Your text from the old Tuck is here." : "Your \(arrival.brought) texts from the old Tuck are here."
        note.more = arrival.left > 0 ? "\(arrival.left) more found no free key and are still in its file." : "In the same order. \(shortcut.name) opens this in any app."
    }

    // MARK: Keys

    func press(_ key: Key, shift: Bool = false) {
        guard copied == nil else { return }
        switch (screen, held[key.index]) {
        case (.moving(let from, let seen), let there): move(from, seen, to: key, there)
        case (.keys, .unreadable): note = Note(text: "The file for \(name(key)) isn’t text that Tuck can read. It stays as it is.", isBad: true); changed()
        case (.keys, .text) where !shift: copy(key)
        case (.keys, _): edit(key)
        default: break
        }
    }

    /// Copies and closes. If Tuck ever pastes the text too, that starts here, once it is on the clipboard.
    private func copy(_ key: Key) {
        attempt {
            guard let text = try store.read(key) else { return look() }
            try Clipboard.put(text)
            copied = key
            changed()
            isCopied()
        }
    }

    func edit(_ key: Key) {
        guard held[key.index] != .unreadable else { return press(key) }
        note = Note()
        if case .text(let text) = held[key.index] {
            (screen, draft) = (.editing(key, over: text), text)
        } else {
            (screen, draft) = (.editing(key, over: nil), "")
            if Copied.isOpen, let text = Copied.text, !held.contains(.text(text)) { draft = text }
        }
        changed()
    }

    /// The person typed.
    func type(_ text: String) {
        draft = text
        note = Note()
        changed()
    }

    func useCopied() {
        if let text = Copied.text { draft = text }
        note = Note()
        changed()
    }

    func save() {
        guard case .editing(let key, let over) = screen, !draft.tidy.isEmpty else { return }
        look()
        if let same = Key.all.first(where: { $0 != key && held[$0.index] == .text(draft.tidy) }) {
            note = Note(text: "This text is already on \(name(same)).", isBad: true)
            return changed()
        }
        attempt {
            do { try store.put(draft, on: key, over: over) } catch let trouble as Trouble where trouble.code == "changed" {
                let now = try store.read(key)
                screen = .editing(key, over: now)
                throw Trouble(code: "changed", say: now.map { "Meanwhile \(name(key)) got “\($0.brief(40))”. Save again to replace it." } ?? "Meanwhile \(name(key)) was emptied. Save again to put this on it.")
            }
            home(over.map(draft.tidy.isExactly) == true ? Note() : Note(text: "Saved on \(name(key)).", canUndo: true))
        }
    }

    func remove() {
        guard case .editing(let key, let over?) = screen else { return }
        attempt {
            try store.remove(key, seen: over)
            home(Note(text: "Deleted “\(over.brief(60))”.", canUndo: true))
        }
    }

    func startMoving() {
        guard case .editing(let key, let over?) = screen, !isUnfinished else { return }
        screen = .moving(key, over)
        note = Note(text: "Press the key it should move to. Now on \(name(key)).")
        changed()
    }

    func move(_ from: Key, _ seen: String, to: Key, _ there: Held) {
        guard from != to, there != .unreadable else { return home() }
        attempt {
            let other: String? = if case .text(let text) = there { text } else { nil }
            try store.move(from, to: to, seen: seen, there: other)
            home(Note(text: other == nil ? "Moved to \(name(to))." : "Swapped \(name(from)) and \(name(to)).", canUndo: true))
        }
    }

    func undo(redo: Bool = false) {
        guard screen == .keys, copied == nil else { return }
        attempt {
            guard let change = try store.undo(redo: redo) else { return home(Note(text: redo ? "There is nothing to do again." : "There is nothing to undo.")) }
            let names = change.keys.map { name(Key(name: $0)!) }.joined(separator: " and ")
            home(Note(text: change.keys.count == 2 ? "\(names) are back." : change.after[0].map { "\(names) is “\($0.brief(60))” again." } ?? "\(names) is empty again."))
        }
    }

    /// Back to the keys. The words of an unfinished text go.
    func home(_ new: Note = Note()) {
        (screen, note, draft, isRecording) = (.keys, new, "", false)
        look()
    }

    /// The panel went away.
    func closed() { isRecording = false }

    // MARK: Settings

    func toggleSettings() {
        guard !isUnfinished else { note = Note(text: "Save this text or cancel it first.", isBad: true); return changed() }
        let isOpen = screen == .settings
        home()
        guard !isOpen else { return }
        screen = .settings
        missing = (try? store.missing().count) ?? 0
        changed()
    }

    func record() {
        isRecording.toggle()
        note = Note()
        changed()
    }

    func record(_ new: Shortcut?) {
        isRecording = false
        defer { changed() }
        guard let new, new != shortcut else { return }
        guard !isTaken(new) else { note = Note(text: "\(new.name) is used by another app, so \(shortcut.name) stays.", isBad: true); return }
        change { $0.shortcut = new }
        Hotkeys.listen(to: Place.shortcut(settings))
    }

    /// Tuck lets go of its own shortcut first, which would look like another app's.
    private func isTaken(_ shortcut: Shortcut) -> Bool {
        Hotkeys.listen(to: nil)
        defer { Hotkeys.listen(to: Place.shortcut(settings)) }
        return shortcut.isTaken
    }

    func togglePocket() { change { $0.pocket.toggle() } }
    func toggleLogin() { attempt { try Login.set(!Login.isOn); changed() } }

    private func change(_ edit: (inout Settings) -> Void) {
        var new = settings
        edit(&new)
        attempt { try new.save(); settings = new; changed() }
    }

    func bringOver() {
        attempt {
            let arrival = try store.bringOver()
            home(Note(text: "\(arrival.brought) \(arrival.brought == 1 ? "text" : "texts") from the old Tuck came over.\(arrival.left > 0 ? " \(arrival.left) more found no free key." : "")"))
        }
    }

    func start(empty: Bool) {
        attempt {
            guard let arrival = try store.open(ignoringOld: empty) else { return home() }
            home()
            welcome(arrival)
            changed()
        }
    }

    func showFiles() {
        let path = screen == .unreadable ? store.old! : store.path(Key.all.first { held[$0.index] != .empty } ?? Key.all[0])
        if Place.test == nil { NSWorkspace.shared.selectFile(path, inFileViewerRootedAtPath: store.home) } else { note = Note(text: "Finder would show \(path)"); changed() }
    }

    /// The command line changed the settings.
    func reload() {
        settings = .now
        Hotkeys.listen(to: Place.shortcut(settings))
        changed()
    }

    // MARK: Trouble

    private func attempt(_ body: () throws -> Void) {
        do { try body() } catch { complain(error) }
    }
    private func complain(_ error: Error) {
        note = Note(text: (error as? Trouble)?.say ?? error.localizedDescription, isBad: true)
        changed()
    }

    private func name(_ key: Key) -> String { letters[key.index] }
}

/// What the person copied elsewhere.
enum Copied {
    static let board = Place.clipboard.map { NSPasteboard(name: .init($0)) } ?? .general
    private static var isPrivate: Bool { board.types?.contains(.init("org.nspasteboard.ConcealedType")) == true }

    /// Whether Tuck may look without macOS asking the person first.
    static var isOpen: Bool { Place.clipboard != nil || board.accessBehavior == .alwaysAllow }
    static var isThere: Bool { !isPrivate && board.availableType(from: [.string]) != nil }
    static var text: String? { isThere ? board.string(forType: .string).map(\.tidy).flatMap { $0.isEmpty ? nil : $0 } : nil }
}

/// Opening when the person logs in. A try only pretends.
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
