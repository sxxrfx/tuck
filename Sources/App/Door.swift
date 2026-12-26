import Darwin
import Foundation

enum Door {
    private static var source: DispatchSourceRead?, lock: Int32 = -1

    static func listen(_ asked: @escaping ([String], @escaping (String) -> Void) -> Void) -> Bool {
        lock = Darwin.open(Place.home + "/running", O_RDWR | O_CREAT | O_CLOEXEC, 0o600)
        // A full disk has no room for a new lock, but Tuck still copies.
        guard hold(true) else { return false }
        let door = socket(AF_UNIX, SOCK_STREAM, 0)
        _ = fcntl(door, F_SETFD, FD_CLOEXEC)
        unlink(Place.home + "/door")
        guard at(door, bind) == 0, chmod(Place.home + "/door", 0o600) == 0, Darwin.listen(door, 8) == 0 else { close(door); return true }
        source = DispatchSource.makeReadSource(fileDescriptor: door, queue: .main)
        source!.setEventHandler {
            let line = accept(door, nil, nil)
            guard line >= 0 else { return }
            _ = fcntl(line, F_SETFD, FD_CLOEXEC)
            var user = uid_t(), group = gid_t()
            guard getpeereid(line, &user, &group) == 0, user == getuid(), let question = hear(line, for: 1),
                  let words = try? JSONDecoder().decode([String].self, from: question) else { close(line); return }
            asked(words) { answer in say(answer, line); close(line) }
        }
        source!.resume()
        return true
    }

    @discardableResult static func hold(_ on: Bool) -> Bool { lock < 0 || flock(lock, on ? LOCK_EX | LOCK_NB : LOCK_UN) == 0 }

    static func ask(_ words: [String]) -> Reply {
        let line = socket(AF_UNIX, SOCK_STREAM, 0)
        defer { close(line) }
        guard at(line, connect) == 0, let question = try? JSONEncoder().encode(words) else { return .closed }
        say(String(decoding: question, as: UTF8.self), line)
        return hear(line, for: Place.hearing).map { .said(String(decoding: $0, as: UTF8.self)) } ?? .silent
    }

    /// A socket's path may be 103 bytes long, so it is used from inside its folder.
    private static func at(_ socket: Int32, _ use: (Int32, UnsafePointer<sockaddr>, socklen_t) -> Int32) -> Int32 {
        let before = Darwin.open(".", O_RDONLY | O_CLOEXEC)
        defer { fchdir(before); close(before) }
        guard chdir(Place.home) == 0 else { return -1 }
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutableBytes(of: &address.sun_path) { $0.copyBytes(from: "door".utf8) }
        return withUnsafePointer(to: &address) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { use(socket, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) } }
    }

    private static func say(_ text: String, _ line: Int32) {
        var rest = Array((text + "\n").utf8)[...]
        while !rest.isEmpty {
            let wrote = rest.withUnsafeBytes { write(line, $0.baseAddress, $0.count) }
            guard wrote > 0 else { break }
            rest = rest.dropFirst(wrote)
        }
    }

    private static func hear(_ line: Int32, for seconds: Int) -> Data? {
        var wait = timeval(tv_sec: seconds, tv_usec: 0), all = Data(), some = [UInt8](repeating: 0, count: 4096)
        setsockopt(line, SOL_SOCKET, SO_RCVTIMEO, &wait, socklen_t(MemoryLayout<timeval>.size))
        while true {
            let got = read(line, &some, some.count)
            guard got > 0, all.count < 8_000_000 else { return nil }
            all.append(contentsOf: some[..<got])
            // macOS sometimes doesn't pass on that the other side stopped talking, so a line's end is written out.
            if all.last == 10 { return all.dropLast() }
        }
    }
}
