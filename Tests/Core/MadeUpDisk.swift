import Darwin

/// What is on a disk. Small, so that a test can keep the one from after every single step.
struct Contents {
    struct Node { var bytes: [UInt8] = [], isFolder = false, changed = 0, isRaw = false }
    var names: [String: Int] = ["/": 0], nodes: [Int: Node] = [0: Node(isFolder: true)], next = 1

    subscript(_ path: String) -> Node? {
        get { names[path].flatMap { nodes[$0] } }
        set {
            if let old = names[path] { nodes[old] = newValue; if newValue == nil { names[path] = nil } }
            else if let newValue { (names[path], nodes[next]) = (next, newValue); next += 1 }
        }
    }
    func text(_ path: String) -> String? { self[path].map { String(decoding: $0.bytes, as: UTF8.self) } }

    /// The same for two disks that Tuck can't tell apart. Its records only count upwards.
    var essence: String {
        var all = "", number = 0
        for path in names.keys.sorted() where !path.hasSuffix("/lock") {
            let node = nodes[names[path]!]!
            if path.hasPrefix("/t/undo/0") { number += 1; all += "#\(number)\(path.drop { $0 != "." })" } else { all += path }
            all += "\(node.isFolder ? "/" : "=")\(String(decoding: node.bytes, as: UTF8.self))\(node.isRaw ? "?" : "")\(node.changed < MadeUpDisk.now - 86_400 ? "old" : "")\n"
        }
        return all
    }

    /// After a power cut a file that wasn't flushed may hold only a part.
    var torn: Contents {
        var new = self
        for (at, node) in nodes where node.isRaw { new.nodes[at]!.bytes = Array(node.bytes.prefix(node.bytes.count / 2)); new.nodes[at]!.isRaw = false }
        return new
    }
}

/// Behaves as MacDisk does, which `the made-up disk` proves, but one call can be made to go wrong, and all that was on it stays known.
enum MadeUpDisk {
    /// `never`: nothing can be written at all, for this reason.
    enum Trouble { case fails(Int32), never(Int32), full, interrupted, short, meanwhile(() -> Void) }
    private struct Handle { let node: Int, isForWriting: Bool; var at = 0 }

    static var it = Contents(), now = 10_000_000
    static var calls = 0, trouble: (at: Int, what: Trouble)?
    /// What could happen at each call, so that a test needn't try what can't.
    static var kinds: [(needsRoom: Bool, carries: Bool, isLocked: Bool)] = []
    /// Every state since the last full flush: a power cut can bring back any of them.
    static var since = [Contents](), states = [Contents](), keepsStates = false
    private static var handles: [Int32: Handle] = [:], locks: [Int: Int32] = [:], free: Int32 = 100

    static func use(_ contents: Contents) {
        (it, since, states, handles, locks, trouble, calls, kinds) = (contents, [contents], [], [:], [:], nil, 0, [])
    }

    private static func fail(_ why: Int32) -> Int32 { errno = why; return -1 }
    private static func changed() { if keepsStates { since.append(it); states.append(it) } }

    /// Counts a call. True when it has to fail.
    private static func goesWrong(needsRoom: Bool = false, carries: Bool = false) -> Bool {
        calls += 1
        if trouble == nil { kinds.append((needsRoom, carries, !locks.isEmpty)) }
        guard let (at, what) = trouble else { return false }
        switch what {
        case .fails(let why) where at == calls: errno = why; return true
        case .never(let why) where needsRoom: errno = why; return true
        case .full where at <= calls && needsRoom: errno = ENOSPC; return true
        case .meanwhile(let work) where at == calls:
            trouble = nil
            let mine = calls
            work()
            calls = mine
        default: break
        }
        return false
    }
    private static func parent(_ path: String) -> Int32? {
        let above = path.lastIndex(of: "/").map { $0 == path.startIndex ? "/" : String(path[..<$0]) } ?? "/"
        guard let node = it[above] else { return above == "/" ? ENOENT : parent(above) ?? ENOENT }
        return node.isFolder ? nil : ENOTDIR
    }

    static func open(_ path: String, _ how: Int32) -> Int32 {
        if goesWrong(needsRoom: how & O_CREAT != 0 && it[path] == nil) { return -1 }
        if let why = parent(path) { return fail(why) }
        if let node = it[path] {
            if how & O_EXCL != 0 { return fail(EEXIST) }
            if node.isFolder, how & (O_WRONLY | O_RDWR) != 0 { return fail(EISDIR) }
        } else {
            guard how & O_CREAT != 0 else { return fail(ENOENT) }
            it[path] = Contents.Node(changed: now)
            changed()
        }
        free += 1
        handles[free] = Handle(node: it.names[path]!, isForWriting: how & O_WRONLY != 0)
        return free
    }
    @discardableResult static func close(_ file: Int32) -> Int32 {
        guard let handle = handles.removeValue(forKey: file) else { return fail(EBADF) }
        if locks[handle.node] == file { locks[handle.node] = nil }
        return goesWrong() ? -1 : 0
    }
    static func read(_ file: Int32, _ to: UnsafeMutableRawBufferPointer) -> Int {
        if goesWrong(carries: true) { return -1 }
        guard let handle = handles[file], !handle.isForWriting, let node = it.nodes[handle.node] else { return Int(fail(EBADF)) }
        if node.isFolder { return Int(fail(EISDIR)) }
        var bytes = node.bytes.dropFirst(handle.at).prefix(to.count)
        if case (calls, .interrupted)? = trouble { return Int(fail(EINTR)) }
        if case (calls, .short)? = trouble { bytes = bytes.prefix((bytes.count + 1) / 2) }
        to.copyBytes(from: bytes)
        handles[file]!.at += bytes.count
        return bytes.count
    }
    static func write(_ file: Int32, _ from: UnsafeRawBufferPointer) -> Int {
        if goesWrong(needsRoom: true, carries: true) { return -1 }
        guard let handle = handles[file], it.nodes[handle.node] != nil else { return Int(fail(EBADF)) }
        if case (calls, .interrupted)? = trouble { return Int(fail(EINTR)) }
        var count = from.count
        if case (calls, .short)? = trouble { count = (count + 1) / 2 }
        it.nodes[handle.node]!.changed = now
        for part in [0..<count / 2, count / 2..<count] where !part.isEmpty {
            let at = handles[file]!.at, end = it.nodes[handle.node]!.bytes.count
            it.nodes[handle.node]!.bytes.replaceSubrange(at..<max(at, min(at + part.count, end)), with: from[part])
            handles[file]!.at += part.count
            it.nodes[handle.node]!.isRaw = true
            changed()
        }
        return count
    }
    @discardableResult static func flush(_ file: Int32, _ how: Int32?) -> Int32 {
        if goesWrong() { return -1 }
        guard let handle = handles[file], it.nodes[handle.node] != nil else { return fail(EBADF) }
        if how == F_FULLFSYNC {
            for at in it.nodes.keys { it.nodes[at]!.isRaw = false }
            since = []
        } else { it.nodes[handle.node]!.isRaw = false }
        changed()
        return 0
    }
    static func lock(_ file: Int32) -> Bool {
        guard !goesWrong(), let node = handles[file]?.node, locks[node] == nil || locks[node] == file else { return false }
        locks[node] = file
        return true
    }
    static func size(_ file: Int32) -> Int? {
        if goesWrong() { return nil }
        return handles[file].flatMap { it.nodes[$0.node] }.map { $0.isFolder ? -1 : $0.bytes.count }
    }
    static func changed(_ path: String) -> Int? { goesWrong() ? nil : it[path]?.changed }
    static func exists(_ path: String) -> Bool { goesWrong() ? false : it[path] != nil }
    static func list(_ folder: String) -> [String]? {
        if goesWrong() { return nil }
        guard let node = it[folder] else { _ = fail(parent(folder) ?? ENOENT); return nil }
        guard node.isFolder else { _ = fail(ENOTDIR); return nil }
        let start = folder + "/"
        return it.names.keys.filter { $0.hasPrefix(start) && !$0.dropFirst(start.count).contains("/") && $0 != start }.map { String($0.dropFirst(start.count)) }.sorted()
    }
    static func makeFolder(_ path: String) -> Int32 {
        if goesWrong(needsRoom: true) { return -1 }
        if let why = parent(path) { return fail(why) }
        guard it[path] == nil else { return fail(EEXIST) }
        it[path] = Contents.Node(isFolder: true, changed: now)
        changed()
        return 0
    }
    /// A program that has it open can go on reading.
    private static func remove(_ path: String) {
        if let node = it.names[path], handles.values.contains(where: { $0.node == node }) { it.names[path] = nil } else { it[path] = nil }
    }
    @discardableResult static func rename(_ from: String, _ to: String, _ how: Int32 = 0) -> Int32 {
        if goesWrong(needsRoom: true) { return -1 }
        guard let old = it[from] else { return fail(parent(from) ?? ENOENT) }
        if let why = parent(to) { return fail(why) }
        if from == to { return 0 }
        let there = it[to]
        if how == RENAME_EXCL, there != nil { return fail(EEXIST) }
        if how == RENAME_SWAP, there == nil { return fail(ENOENT) }
        let moving = it.names.filter { $0.key == from || $0.key.hasPrefix(from + "/") }, coming = it.names.filter { $0.key == to || $0.key.hasPrefix(to + "/") }
        if how == RENAME_SWAP {
            for path in moving.keys { it.names[path] = nil }
            for path in coming.keys { it.names[path] = nil }
            for (path, node) in moving { it.names[to + path.dropFirst(from.count)] = node }
            for (path, node) in coming { it.names[from + path.dropFirst(to.count)] = node }
            changed()
            return 0
        }
        if let there {
            if there.isFolder != old.isFolder { return fail(there.isFolder ? EISDIR : ENOTDIR) }
            if coming.count > 1 { return fail(ENOTEMPTY) }
            remove(to)
        }
        for (path, node) in moving { (it.names[path], it.names[to + path.dropFirst(from.count)]) = (nil, node) }
        changed()
        return 0
    }
    @discardableResult static func unlink(_ path: String) -> Int32 {
        if goesWrong() { return -1 }
        guard let node = it[path] else { return fail(parent(path) ?? ENOENT) }
        if node.isFolder { return fail(EPERM) }
        remove(path)
        changed()
        return 0
    }
    static func rest() {}
}
