import Foundation
import Testing
@testable import TuckCore

@MainActor
struct StoreTests {
    let directory = FileManager.default.temporaryDirectory.appending(path: "tuck-\(UUID().uuidString)")

    @Test func newestFirstAndSurvivesRelaunch() {
        let store = Store(directory: directory)
        store.add("one")
        store.add("  two\n")
        #expect(store.entries.map(\.text) == ["two", "one"])
        #expect(Store(directory: directory).entries == store.entries)
    }

    @Test func emptyTextIsIgnored() {
        let store = Store(directory: directory)
        #expect(store.add(" \n ") == .empty)
        #expect(store.entries.isEmpty)
    }

    @Test func stopsAtTwentyWithoutLosingAnything() {
        let store = Store(directory: directory)
        for n in 1...20 { #expect(store.add("\(n)") == .added) }
        #expect(store.add("21") == .full)
        #expect(store.entries.count == 20)
        #expect(store.entries.last?.text == "1")
    }

    @Test func sameTextMovesToTopEvenWhenFull() {
        let store = Store(directory: directory)
        for n in 1...20 { store.add("\(n)") }
        #expect(store.add("1") == .movedToTop)
        #expect(store.entries.first?.text == "1")
        #expect(store.entries.count == 20)
    }

    @Test func undoPutsDeletedEntriesBackInPlace() {
        let store = Store(directory: directory)
        for text in ["a", "b", "c", "d"] { store.add(text) }
        let before = store.entries
        store.delete(before[1].id)
        store.delete(before[2].id)
        #expect(store.entries.map(\.text) == ["d", "a"])
        store.undoDelete()
        store.undoDelete()
        #expect(store.entries == before)
        #expect(!store.canUndoDelete)
        #expect(Store(directory: directory).entries == before)
    }

    @Test func undoNeverExceedsTheLimitOrDuplicates() {
        let store = Store(directory: directory)
        for n in 1...20 { store.add("\(n)") }
        store.delete(store.entries[0].id)
        store.add("new")
        store.undoDelete()
        #expect(store.entries.count == 20)

        store.delete(store.entries[0].id)
        store.add("new")
        store.delete(store.entries[5].id)
        store.undoDelete()
        store.undoDelete()
        #expect(Set(store.entries.map(\.text)).count == store.entries.count)
    }

    @Test func unreadableFileIsKept() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: directory.appending(path: "entries.json"))
        let store = Store(directory: directory)
        #expect(store.entries.isEmpty)
        #expect(store.loadError != nil)
        store.add("fresh")
        #expect(Store(directory: directory).entries.map(\.text) == ["fresh"])
        let kept = try FileManager.default.contentsOfDirectory(atPath: directory.path)
            .filter { $0.hasPrefix("entries-unreadable") }
        #expect(kept.count == 1)
        #expect(try String(contentsOf: directory.appending(path: kept[0]), encoding: .utf8) == "not json")
    }

    @Test func fileThatCannotBeReadForNowStaysInPlace() throws {
        Store(directory: directory).add("keep me")
        let path = directory.appending(path: "entries.json").path
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: path)
        #expect(Store(directory: directory).entries.isEmpty)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path)
        #expect(Store(directory: directory).entries.map(\.text) == ["keep me"])
    }

    @Test func repeatedIDsInTheFileBecomeUnique() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let id = UUID()
        try JSONEncoder().encode([Entry(id: id, text: "a"), Entry(id: id, text: "b")])
            .write(to: directory.appending(path: "entries.json"))
        let store = Store(directory: directory)
        #expect(store.entries.map(\.text) == ["a", "b"])
        #expect(Set(store.entries.map(\.id)).count == 2)
    }

    @Test func fileIsPrivateToTheUser() throws {
        let store = Store(directory: directory)
        store.add("secret prompt")
        let mode = try FileManager.default.attributesOfItem(
            atPath: directory.appending(path: "entries.json").path)[.posixPermissions] as? Int
        #expect(mode == 0o600)
    }

    @Test func failedSaveIsReported() throws {
        try Data().write(to: directory)  // a file where the folder should be
        let store = Store(directory: directory)
        store.add("x")
        #expect(store.saveError != nil)

        try FileManager.default.removeItem(at: directory)
        store.retryFailedSave()
        #expect(store.saveError == nil)
        #expect(Store(directory: directory).entries.map(\.text) == ["x"])
    }

    @Test func firstRunIsNotAnError() {
        let store = Store(directory: directory)
        #expect(store.loadError == nil)
        #expect(store.saveError == nil)
    }
}

struct EntryTests {
    @Test func previewIsOneLine() {
        #expect(Entry(text: "a\n\n  b\tc").preview == "a b c")
    }
}
