import Darwin

/// What saving asks of macOS, one call at a time. The tests hand in a disk that can fail, stop or lose its power at each of them.
enum MacDisk {
    static func open(_ path: String, _ how: Int32) -> Int32 { Darwin.open(path, how | O_CLOEXEC, 0o600) }
    @discardableResult static func close(_ file: Int32) -> Int32 { Darwin.close(file) }
    static func read(_ file: Int32, _ to: UnsafeMutableRawBufferPointer) -> Int { Darwin.read(file, to.baseAddress, to.count) }
    static func write(_ file: Int32, _ from: UnsafeRawBufferPointer) -> Int { Darwin.write(file, from.baseAddress, from.count) }
    @discardableResult static func flush(_ file: Int32, _ how: Int32?) -> Int32 { how.map { fcntl(file, $0) } ?? fsync(file) }
    static func lock(_ file: Int32) -> Bool { flock(file, LOCK_EX | LOCK_NB) == 0 }

    /// Below zero for anything but a plain file.
    static func size(_ file: Int32) -> Int? {
        var facts = stat()
        return fstat(file, &facts) == 0 ? facts.st_mode & S_IFMT == S_IFREG ? Int(facts.st_size) : -1 : nil
    }
    static func changed(_ path: String) -> Int? {
        var facts = stat()
        return stat(path, &facts) == 0 ? facts.st_mtimespec.tv_sec : nil
    }

    static func exists(_ path: String) -> Bool { access(path, F_OK) == 0 }
    static func list(_ folder: String) -> [String]? {
        guard let at = opendir(folder) else { return nil }
        defer { closedir(at) }
        var names: [String] = []
        errno = 0
        while let entry = readdir(at) { names.append(withUnsafeBytes(of: &entry.pointee.d_name) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }) }
        return errno == 0 ? names.filter { $0 != "." && $0 != ".." }.sorted() : nil
    }
    static func makeFolder(_ path: String) -> Int32 { mkdir(path, 0o700) }
    @discardableResult static func rename(_ from: String, _ to: String, _ how: Int32 = 0) -> Int32 { how == 0 ? Darwin.rename(from, to) : renamex_np(from, to, UInt32(how)) }
    @discardableResult static func unlink(_ path: String) -> Int32 { Darwin.unlink(path) }

    static var now: Int { time(nil) }
    static func rest() { usleep(5000) }
}
