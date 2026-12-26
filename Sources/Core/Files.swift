import Darwin
import Foundation

/// Something that went wrong, with a word for programs and a sentence for people.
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
    /// Nil when there is no file. Throws when there is one that isn't readable text.
    static func read(_ path: String) throws -> String? {
        let file = open(path, O_RDONLY | O_CLOEXEC | O_NONBLOCK)
        guard file >= 0 else {
            if errno == ENOENT { return nil }
            throw Trouble(code: "unreadable", say: "Tuck can’t read \(path).")
        }
        defer { close(file) }
        var facts = stat()
        guard fstat(file, &facts) == 0, facts.st_mode & S_IFMT == S_IFREG,
              let text = String(validatingUTF8Bytes: try bytes(of: file, size: Int(facts.st_size), path))
        else { throw Trouble(code: "unreadable", say: "Tuck can’t read \(path).") }
        return text
    }

    private static func bytes(of file: Int32, size: Int, _ path: String) throws -> [UInt8] {
        var all = [UInt8](repeating: 0, count: size), have = 0
        while have < size {
            let got = all.withUnsafeMutableBytes { Darwin.read(file, $0.baseAddress! + have, size - have) }
            if got < 0, errno == EINTR { continue }
            guard got >= 0 else { throw Trouble(code: "unreadable", say: "Tuck can’t read \(path).") }
            if got == 0 { break }
            have += got
        }
        return Array(all[..<have])
    }

    /// Writes a new file that is wholly on the disk before anything after it is.
    static func write(_ text: String, to path: String) throws {
        let file = open(path, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC, 0o600)
        guard file >= 0 else { throw Trouble.disk() }
        do {
            var text = text
            try text.withUTF8 { all in
                var rest = UnsafeRawBufferPointer(all)[...]
                while !rest.isEmpty {
                    let wrote = Darwin.write(file, rest.base!, rest.count)
                    if wrote < 0, errno == EINTR { continue }
                    guard wrote > 0 else { throw Trouble.disk() }
                    rest = rest.dropFirst(wrote)
                }
            }
            guard fcntl(file, F_BARRIERFSYNC) == 0 || fsync(file) == 0 else { throw Trouble.disk() }
            guard close(file) == 0 else { throw Trouble.disk() }
        } catch {
            close(file)
            unlink(path)
            throw error
        }
    }

    /// Waits until everything done in a folder so far would survive a power cut.
    static func settle(_ folder: String) {
        let file = open(folder, O_RDONLY | O_CLOEXEC)
        if fcntl(file, F_FULLFSYNC) != 0 { fsync(file) }
        close(file)
    }

    static func makeFolder(_ path: String) throws {
        guard mkdir(path, 0o700) == 0 || errno == EEXIST else { throw Trouble.disk() }
    }

    static func list(_ folder: String) -> [String] { ((try? FileManager.default.contentsOfDirectory(atPath: folder)) ?? []).sorted() }
}

private extension Slice where Base == UnsafeRawBufferPointer {
    var base: UnsafeRawPointer? { UnsafeRawBufferPointer(rebasing: self).baseAddress }
}

private extension String {
    init?(validatingUTF8Bytes bytes: [UInt8]) { self.init(validating: bytes, as: UTF8.self) }
}
