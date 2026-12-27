import Darwin
import Foundation

struct Trouble: Error, Equatable {
    let code: String, say: String

    static func disk(_ number: Int32 = errno) -> Trouble {
        switch number {
        case ENOSPC, EDQUOT: Trouble(code: "full", say: "Your disk is full, so nothing was changed.")
        case EACCES, EPERM, EROFS: Trouble(code: "locked", say: "Tuck isn’t allowed to write to its folder, so nothing was changed.")
        default: Trouble(code: "disk", say: "Saving failed, so nothing was changed. (\(String(cString: strerror(number))))")
        }
    }
}

enum Files {
    static func read(_ path: String) throws -> String? {
        let file = Disk.open(path, O_RDONLY | O_NONBLOCK)
        guard file >= 0 else {
            if errno == ENOENT { return nil }
            throw Trouble.disk()
        }
        defer { Disk.close(file) }
        guard let size = Disk.size(file) else { throw Trouble.disk() }
        guard size >= 0, let text = String(validating: try bytes(of: file, size: size), as: UTF8.self)
        else { throw Trouble(code: "unreadable", say: "Tuck can’t read \(path).") }
        return text
    }

    private static func bytes(of file: Int32, size: Int) throws -> [UInt8] {
        var all = [UInt8](repeating: 0, count: size), have = 0
        while have < size {
            let got = all.withUnsafeMutableBytes { Disk.read(file, UnsafeMutableRawBufferPointer(rebasing: $0[have...])) }
            if got < 0, errno == EINTR { continue }
            guard got >= 0 else { throw Trouble.disk() }
            if got == 0 { break }
            have += got
        }
        return Array(all[..<have])
    }

    /// Writes a new file that is wholly on the disk before anything after it is.
    static func write(_ text: String, to path: String) throws {
        let file = Disk.open(path, O_WRONLY | O_CREAT | O_EXCL)
        guard file >= 0 else { throw Trouble.disk() }
        do {
            var text = text
            try text.withUTF8 { all in
                var rest = UnsafeRawBufferPointer(all)[...]
                while !rest.isEmpty {
                    let wrote = Disk.write(file, UnsafeRawBufferPointer(rebasing: rest))
                    if wrote < 0, errno == EINTR { continue }
                    guard wrote > 0 else { throw Trouble.disk() }
                    rest = rest.dropFirst(wrote)
                }
            }
            guard Disk.flush(file, F_BARRIERFSYNC) == 0 || Disk.flush(file, nil) == 0 else { throw Trouble.disk() }
            guard Disk.close(file) == 0 else { throw Trouble.disk() }
        } catch {
            Disk.close(file)
            Disk.unlink(path)
            throw error
        }
    }

    /// Waits until everything done in a folder so far would survive a power cut.
    static func settle(_ folder: String) {
        let file = Disk.open(folder, O_RDONLY)
        if Disk.flush(file, F_FULLFSYNC) != 0 { Disk.flush(file, nil) }
        Disk.close(file)
    }

    static func makeFolder(_ path: String) throws {
        if Disk.makeFolder(path) == 0 || errno == EEXIST { return }
        guard errno == ENOENT, let above = path.lastIndex(of: "/"), above != path.startIndex else { throw Trouble.disk() }
        try makeFolder(String(path[..<above]))
        guard Disk.makeFolder(path) == 0 || errno == EEXIST else { throw Trouble.disk() }
    }

    static func list(_ folder: String) throws -> [String] {
        if let names = Disk.list(folder) { return names }
        guard errno == ENOENT else { throw Trouble.disk() }
        return []
    }
}
