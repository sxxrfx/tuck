import Foundation

/// The saved entries, newest first, kept in memory and written to disk on every change.
@MainActor
public final class Store {
    public static let limit = 20

    public enum AddResult: Equatable {
        case added, movedToTop, empty, full
    }

    public private(set) var entries: [Entry] = []
    public private(set) var saveError: (any Error)?
    private var deleted: [(entry: Entry, index: Int)] = []
    private let file: URL

    public var isFull: Bool { entries.count >= Self.limit }
    public var canUndoDelete: Bool { !deleted.isEmpty && !isFull }

    public init(directory: URL) {
        file = directory.appending(path: "entries.json")
        load()
    }

    @discardableResult
    public func add(_ raw: String) -> AddResult {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return .empty }
        if let index = entries.firstIndex(where: { $0.text == text }) {
            entries.insert(entries.remove(at: index), at: 0)
            save()
            return .movedToTop
        }
        guard !isFull else { return .full }
        entries.insert(Entry(text: text), at: 0)
        save()
        return .added
    }

    public func delete(_ id: Entry.ID) {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
        deleted.append((entries.remove(at: index), index))
        save()
    }

    public func undoDelete() {
        guard canUndoDelete, let (entry, index) = deleted.popLast() else { return }
        if let duplicate = entries.firstIndex(where: { $0.text == entry.text }) {
            entries.remove(at: duplicate)
        }
        entries.insert(entry, at: min(index, entries.count))
        save()
    }

    private func load() {
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        do {
            entries = try JSONDecoder().decode([Entry].self, from: Data(contentsOf: file))
        } catch {
            // Keep a file we can't read: the next save would replace it.
            let name = "entries-unreadable-\(UUID().uuidString).json"
            try? FileManager.default.moveItem(
                at: file, to: file.deletingLastPathComponent().appending(path: name))
        }
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700])
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes]
            try encoder.encode(entries).write(to: file, options: .atomic)
            try FileManager.default.setAttributes(
                [.posixPermissions: 0o600], ofItemAtPath: file.path)
            saveError = nil
        } catch {
            saveError = error
        }
    }
}
