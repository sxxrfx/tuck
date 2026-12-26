import Darwin
import Foundation

/// What one or two keys held and what they hold now. Two keys always trade what they hold.
struct Change: Codable {
    let keys: [String], before: [String?], after: [String?]
    var reversed: Change { Change(keys: keys, before: after, after: before) }
}

/// The twenty texts, each in a plain file of its own.
///
/// A change is one step on the disk, made while holding a lock and only if the keys still hold what the caller saw.
/// Its record is on the disk first, so it can be taken back for a day, also after Tuck was closed.
final class Store {
    static let longest = 1_000_000

    let home: String, old: String?
    private var keys: String { home + "/keys" }
    private var records: String { home + "/undo" }

    /// `old` is the file of the first Tuck. It is only ever read.
    init(home: String, old: String?) {
        self.home = home
        self.old = old
    }

    func path(_ key: Key) -> String { "\(keys)/\(key.name).txt" }

    /// The text on a key, or nil when it is empty.
    func read(_ key: Key) throws -> String? {
        do { return try Files.read(path(key)).map(\.tidy).flatMap { $0.isEmpty ? nil : $0 } }
        catch { throw Trouble(code: "unreadable", say: "The file for \(key.name) isn’t text that Tuck can read. It stays as it is.") }
    }

    // MARK: Changes

    func put(_ text: String, on key: Key, over seen: String?) throws {
        let text = text.tidy
        guard !text.isEmpty else { throw Trouble(code: "empty", say: "There is no text to save.") }
        guard text.utf8.count <= Self.longest else { throw Trouble(code: "long", say: "This text is too long for a key. The most is 1 MB.") }
        guard seen.map(text.isExactly) != true else { return }
        try make(Change(keys: [key.name], before: [seen], after: [text]))
    }

    func remove(_ key: Key, seen: String) throws {
        try make(Change(keys: [key.name], before: [seen], after: [nil]))
    }

    /// Moves a text to another key. A text that is there already moves the other way.
    func move(_ from: Key, to: Key, seen: String, there: String?) throws {
        guard from != to else { return }
        try make(Change(keys: [from.name, to.name], before: [seen, there], after: [there, seen]))
    }

    /// Takes back the last change, or makes it again. Nil when there is none.
    func undo(redo: Bool = false) throws -> Change? {
        _ = try open()
        return try locked {
            tidyRecords()
            // They are in the order of the changes. Undo takes the last one that is done, redo the one right after that.
            let names = names, last = names.lastIndex { $0.hasSuffix(Mark.done.rawValue) }
            guard let name = redo ? names.dropFirst(last.map { $0 + 1 } ?? 0).first : last.map({ names[$0] }), let record = record(name) else { return nil }
            let change = redo ? record : record.reversed
            guard try holds(change.before, on: change.keys) else { throw changed(change.keys) }
            let going = mark(name, .now)
            do { try perform(change) } catch { mark(going, redo ? .undone : .done); throw error }
            mark(going, redo ? .done : .undone)
            Files.settle(records)
            return change
        }
    }

    private func make(_ change: Change) throws {
        _ = try open()
        try locked {
            tidyRecords()
            guard try holds(change.before, on: change.keys) else { throw changed(change.keys) }
            try Files.makeFolder(records)
            let number = names.last.flatMap { Int($0.prefix(9)) } ?? 0, name = String(format: "%09d", number + 1) + Mark.now.rawValue
            try Files.write(String(decoding: JSONEncoder().encode(change), as: UTF8.self), to: temporary)
            guard rename(temporary, "\(records)/\(name)") == 0 else { throw Trouble.disk() }
            do { try perform(change) } catch { unlink("\(records)/\(name)"); throw error }
            mark(name, .done)
        }
    }

    // MARK: Records

    /// What a record's name says about its change. `now` is on it while the keys change.
    private enum Mark: String { case done = ".done", undone = ".undone", now = ".now" }

    /// In the order of the changes. Other files, such as one of Finder's, are left alone.
    private var names: [String] { Files.list(records).filter { $0.prefix(9).allSatisfy(("0"..."9").contains) && Mark(rawValue: String($0.dropFirst(9))) != nil } }

    @discardableResult private func mark(_ name: String, _ mark: Mark) -> String {
        let marked = "\(name.prefix(9))\(mark.rawValue)"
        rename("\(records)/\(name)", "\(records)/\(marked)")
        return marked
    }

    private func record(_ name: String) -> Change? {
        (try? Files.read("\(records)/\(name)")).flatMap { try? JSONDecoder().decode(Change.self, from: Data($0.utf8)) }
    }

    /// Finds out whether a change happened during which Tuck was killed, and forgets what is more than a day old or was taken back before a newer change.
    private func tidyRecords() {
        var undone: [String] = []
        func forget(_ name: String) { unlink("\(records)/\(name)") }
        for var name in names {
            var facts = stat()
            if stat("\(records)/\(name)", &facts) == 0, facts.st_mtimespec.tv_sec < time(nil) - 86_400 { forget(name); continue }
            if name.hasSuffix(Mark.now.rawValue), let record = record(name) {
                Files.settle(keys)
                let happened = (try? holds(record.before, on: record.keys)) != true
                // A new change that never happened mustn't come between those that can be made again.
                if !happened, !undone.isEmpty { forget(name); continue }
                name = mark(name, happened ? .done : .undone)
            }
            if name.hasSuffix(Mark.undone.rawValue) { undone.append(name) } else { undone.forEach(forget); undone = [] }
        }
    }

    /// The one step that changes what keys hold. Whoever dies here leaves the old state or the new one, never a mix.
    private func perform(_ change: Change) throws {
        let paths = change.keys.map { path(Key(name: $0)!) }
        for (path, text) in zip(paths, change.before) where text == nil { unlink(path) } // A file with nothing but spaces in it.
        let done: Int32
        if paths.count == 2 {
            done = switch (change.before[0], change.before[1]) {
            case (_, nil): renamex_np(paths[0], paths[1], UInt32(RENAME_EXCL))
            case (nil, _): renamex_np(paths[1], paths[0], UInt32(RENAME_EXCL))
            default: renamex_np(paths[0], paths[1], UInt32(RENAME_SWAP))
            }
        } else if let text = change.after[0] {
            try Files.write(text, to: temporary)
            done = renamex_np(temporary, paths[0], change.before[0] == nil ? UInt32(RENAME_EXCL) : 0)
        } else {
            done = unlink(paths[0])
        }
        guard done == 0 else {
            let trouble = errno == EEXIST ? changed(change.keys) : Trouble.disk()
            unlink(temporary)
            throw trouble
        }
        Files.settle(keys)
    }

    private func holds(_ texts: [String?], on names: [String]) throws -> Bool {
        try zip(names, texts).allSatisfy { name, text in
            let now = try read(Key(name: name)!)
            return if let now, let text { now.isExactly(text) } else { now == nil && text == nil }
        }
    }

    private func changed(_ names: [String]) -> Trouble {
        Trouble(code: "changed", say: "\(names.joined(separator: " or ")) has another text by now, so nothing was changed.")
    }

    // MARK: The first time

    /// What the first Tuck's file brought.
    struct Arrival: Equatable { var brought = 0, left = 0 }

    /// Makes the folder for the keys, with the texts of the first Tuck in it. Nil when it is there already.
    /// The folder is filled under another name first, so it is either not there or complete.
    func open(ignoringOld: Bool = false) throws -> Arrival? {
        if access(keys, F_OK) == 0 { return nil }
        try FileManager.default.createDirectory(atPath: home, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        return try locked {
            if access(keys, F_OK) == 0 { return nil }
            let texts = ignoringOld ? [] : try oldTexts(), filling = home + "/keys-new"
            try? FileManager.default.removeItem(atPath: filling)
            try Files.makeFolder(filling)
            for (key, text) in zip(Key.all, texts) { try Files.write(text, to: "\(filling)/\(key.name).txt") }
            guard renamex_np(filling, keys, UInt32(RENAME_EXCL)) == 0 else { throw Trouble.disk() }
            Files.settle(home)
            return Arrival(brought: min(texts.count, Key.all.count), left: max(0, texts.count - Key.all.count))
        }
    }

    /// The first Tuck's texts that are on no key.
    func missing() throws -> [String] {
        let here = Key.all.compactMap { try? read($0) }
        return try oldTexts().filter { text in !here.contains { $0.isExactly(text) } }
    }

    /// Puts them on the empty keys, as far as those go.
    func bringOver() throws -> Arrival {
        if let arrival = try open() { return arrival }
        var arrival = Arrival()
        for text in try missing() {
            guard let key = Key.all.first(where: isEmpty) else { arrival.left += 1; continue }
            try make(Change(keys: [key.name], before: [nil], after: [text]))
            arrival.brought += 1
        }
        return arrival
    }

    private func isEmpty(_ key: Key) -> Bool { do { return try read(key) == nil } catch { return false } }

    private func oldTexts() throws -> [String] {
        let trouble = Trouble(code: "old", say: "Tuck can’t read the old Tuck’s file. Your texts are still in it.")
        guard let old else { return [] }
        guard let text = try? Files.read(old) else { if access(old, F_OK) != 0 && errno == ENOENT { return [] }; throw trouble }
        guard let entries = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [Any] else { throw trouble }
        var texts: [String] = []
        for entry in entries {
            guard let text = ((entry as? [String: Any])?["text"] as? String)?.tidy else { throw trouble }
            if !text.isEmpty, !texts.contains(where: text.isExactly) { texts.append(text) }
        }
        return texts
    }

    // MARK: One at a time

    private var temporary: String { home + "/new" }

    /// Runs with every other Tuck kept out, and clears away what a killed one left half-written.
    private func locked<T>(_ body: () throws -> T) throws -> T {
        let lock = Darwin.open(home + "/lock", O_RDWR | O_CREAT | O_CLOEXEC, 0o600)
        guard lock >= 0 else {
            if errno == ENOENT { throw Trouble(code: "gone", say: "Tuck’s folder is gone.") }
            throw Trouble.disk()
        }
        defer { close(lock) }
        var tries = 0
        while flock(lock, LOCK_EX | LOCK_NB) != 0 {
            tries += 1
            guard tries < 400 else { throw Trouble(code: "busy", say: "Another copy of Tuck is busy, so nothing was changed.") }
            usleep(5000)
        }
        unlink(temporary)
        return try body()
    }
}
