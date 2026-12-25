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
    /// Set when the file was there but couldn't be read.
    public private(set) var loadError: (any Error)?
    /// The file stays where it is until the first save, in case it can be read next time.
    private var hasUnreadFile = false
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

    /// Tries again after a failed save, so a passing problem doesn't cost anything.
    public func retryFailedSave() {
        if saveError != nil { save() }
    }

    private func load() {
        do {
            var seen: Set<Entry.ID> = []
            entries = try JSONDecoder().decode([Entry].self, from: Data(contentsOf: file)).map {
                // An edited file can repeat an ID, and the list needs them to be unique.
                seen.insert($0.id).inserted ? $0 : Entry(text: $0.text)
            }
        } catch CocoaError.fileReadNoSuchFile {
            return
        } catch {
            loadError = error
            hasUnreadFile = true
        }
    }

    /// Keeps a file we couldn't read, which saving would otherwise replace.
    private func setUnreadFileAside() throws {
        guard hasUnreadFile else { return }
        if FileManager.default.fileExists(atPath: file.path) {
            let name = "entries-unreadable-\(UUID().uuidString).json"
            try FileManager.default.moveItem(
                at: file, to: file.deletingLastPathComponent().appending(path: name))
        }
        hasUnreadFile = false
    }

    private func save() {
        do {
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700])
            try setUnreadFileAside()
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
