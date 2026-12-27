import Darwin
import Foundation

struct Change: Codable {
    let keys: [String], before: [String?], after: [String?]
    var reversed: Change { Change(keys: keys, before: after, after: before) }
}

final class Store {
    static let longest = 1_000_000
    private static let writer = { let writer = JSONEncoder(); writer.outputFormatting = .sortedKeys; return writer }()

    let home: String, old: String?
    private var keys: String { home + "/keys" }
    private var records: String { home + "/undo" }

    init(home: String, old: String?) {
        self.home = home
        self.old = old
    }

    func path(_ key: Key) -> String { "\(keys)/\(key.name).txt" }

    func read(_ key: Key) throws -> String? {
        do { return try Files.read(path(key)).map(\.tidy).flatMap { $0.isEmpty ? nil : $0 } }
        catch let trouble as Trouble { throw Trouble(code: trouble.code, say: trouble.code == "unreadable" ? "The file for \(key.name) isn’t text that Tuck can read. It stays as it is." : "Tuck can’t read the file for \(key.name) now, so nothing was changed.") }
    }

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

    func move(_ from: Key, to: Key, seen: String, there: String?) throws {
        guard from != to else { return }
        try make(Change(keys: [from.name, to.name], before: [seen, there], after: [there, seen]))
    }

    func undo(redo: Bool = false) throws -> Change? {
        _ = try open()
        return try locked {
            let names = try tidyRecords(), last = names.lastIndex { $0.hasSuffix(Mark.done.rawValue) }
            guard let name = redo ? names.dropFirst(last.map { $0 + 1 } ?? 0).first : last.map({ names[$0] }), let record = try record(name) else { return nil }
            let change = redo ? record : record.reversed
            guard try holds(change.before, on: change.keys) else { throw changed(change.keys) }
            guard let going = mark(name, .now) else { throw Trouble.disk() }
            do { try perform(change) } catch { mark(going, redo ? .undone : .done); throw error }
            mark(going, redo ? .done : .undone)
            Files.settle(records)
            return change
        }
    }

    private func make(_ change: Change) throws {
        _ = try open()
        try locked {
            let last = try tidyRecords().last
            guard try holds(change.before, on: change.keys) else { throw changed(change.keys) }
            try Files.makeFolder(records)
            let number = last.flatMap { Int($0.prefix(9)) } ?? 0, name = String(format: "%09d", number + 1) + Mark.now.rawValue
            try Files.write(String(decoding: Self.writer.encode(change), as: UTF8.self), to: temporary)
            guard Disk.rename(temporary, "\(records)/\(name)") == 0 else { throw Trouble.disk() }
            do { try perform(change) } catch { Disk.unlink("\(records)/\(name)"); throw error }
            mark(name, .done)
        }
    }

    private enum Mark: String { case done = ".done", undone = ".undone", now = ".now" }

    private func names() throws -> [String] { try Files.list(records).filter { $0.prefix(9).allSatisfy(("0"..."9").contains) && Mark(rawValue: String($0.dropFirst(9))) != nil } }

    /// Nil when the disk didn't take it. A change that is still marked as going on is looked into by the next one.
    @discardableResult private func mark(_ name: String, _ mark: Mark) -> String? {
        let marked = "\(name.prefix(9))\(mark.rawValue)"
        return Disk.rename("\(records)/\(name)", "\(records)/\(marked)") == 0 ? marked : nil
    }

    private func record(_ name: String) throws -> Change? {
        do { return try Files.read("\(records)/\(name)").flatMap { try? JSONDecoder().decode(Change.self, from: Data($0.utf8)) } }
        catch let trouble as Trouble where trouble.code == "unreadable" { return nil }
    }

    private func tidyRecords() throws -> [String] {
        var undone: [String] = []
        func forget(_ name: String) { Disk.unlink("\(records)/\(name)") }
        for var name in try names() {
            if let changed = Disk.changed("\(records)/\(name)"), changed < Disk.now - 86_400 { forget(name); continue }
            if name.hasSuffix(Mark.now.rawValue) {
                // Whether it happened can be seen only now, before anything else changes.
                guard let record = try record(name) else { forget(name); continue }
                Files.settle(keys)
                let happened: Bool
                do { happened = try !holds(record.before, on: record.keys) } catch let trouble as Trouble where trouble.code == "unreadable" { happened = true }
                if !happened, !undone.isEmpty { forget(name); continue }
                guard let marked = mark(name, happened ? .done : .undone) else { throw Trouble.disk() }
                name = marked
            }
            if name.hasSuffix(Mark.undone.rawValue) { undone.append(name) } else { undone.forEach(forget); undone = [] }
        }
        return try names()
    }

    private func perform(_ change: Change) throws {
        let paths = change.keys.map { path(Key(name: $0)!) }
        for (path, text) in zip(paths, change.before) where text == nil { Disk.unlink(path) }
        let done: Int32
        if paths.count == 2 {
            done = switch (change.before[0], change.before[1]) {
            case (_, nil): Disk.rename(paths[0], paths[1], RENAME_EXCL)
            case (nil, _): Disk.rename(paths[1], paths[0], RENAME_EXCL)
            default: Disk.rename(paths[0], paths[1], RENAME_SWAP)
            }
        } else if let text = change.after[0] {
            try Files.write(text, to: temporary)
            done = Disk.rename(temporary, paths[0], change.before[0] == nil ? RENAME_EXCL : 0)
        } else {
            done = Disk.unlink(paths[0])
        }
        guard done == 0 else {
            let trouble = errno == EEXIST ? changed(change.keys) : Trouble.disk()
            Disk.unlink(temporary)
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

    struct Arrival: Equatable { var brought = 0, left = 0 }

    func open(ignoringOld: Bool = false) throws -> Arrival? {
        if Disk.exists(keys) { return nil }
        try Files.makeFolder(home)
        return try locked {
            if Disk.exists(keys) { return nil }
            let texts = ignoringOld ? [] : try oldTexts(), filling = home + "/keys-new"
            try Files.makeFolder(filling)
            for name in try Files.list(filling) { Disk.unlink("\(filling)/\(name)") }
            for (key, text) in zip(Key.all, texts) { try Files.write(text, to: "\(filling)/\(key.name).txt") }
            guard Disk.rename(filling, keys, RENAME_EXCL) == 0 else { throw Trouble.disk() }
            Files.settle(home)
            return Arrival(brought: min(texts.count, Key.all.count), left: max(0, texts.count - Key.all.count))
        }
    }

    func missing() throws -> [String] {
        let here = Key.all.compactMap { try? read($0) }
        return try oldTexts().filter { text in !here.contains { $0.isExactly(text) } }
    }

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
        let file: String?
        do { file = try Files.read(old) } catch { throw trouble }
        guard let text = file else { return [] }
        guard let entries = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [Any] else { throw trouble }
        var texts: [String] = []
        for entry in entries {
            guard let text = ((entry as? [String: Any])?["text"] as? String)?.tidy else { throw trouble }
            if !text.isEmpty, !texts.contains(where: text.isExactly) { texts.append(text) }
        }
        return texts
    }

    private var temporary: String { home + "/new" }

    private func locked<T>(_ body: () throws -> T) throws -> T {
        let lock = Disk.open(home + "/lock", O_RDWR | O_CREAT)
        guard lock >= 0 else {
            if errno == ENOENT { throw Trouble(code: "gone", say: "Tuck’s folder is gone.") }
            throw Trouble.disk()
        }
        defer { Disk.close(lock) }
        var tries = 0
        while !Disk.lock(lock) {
            tries += 1
            guard tries < 400 else { throw Trouble(code: "busy", say: "Another copy of Tuck is busy, so nothing was changed.") }
            Disk.rest()
        }
        Disk.unlink(temporary)
        return try body()
    }
}
