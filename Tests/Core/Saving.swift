import Darwin

// The promise: a text that Tuck showed as saved is never lost and never changes its key by itself, whatever ends, fails or happens meanwhile.
// `Truth` says in a few lines what each change should do. The walk makes every change from every state it reaches, on the real code,
// and compares after every single call to the disk.

struct Truth {
    struct Step { let keys: [Int], before: [String?], after: [String?] }
    var keys: [String?], past: [Step] = [], future: [Step] = []

    mutating func make(_ keys: [Int], _ before: [String?], _ after: [String?]) -> String {
        guard keys.map({ self.keys[$0] }) == before else { return "changed" }
        put(keys, after)
        past.append(Step(keys: keys, before: before, after: after))
        future = []
        return "done"
    }
    private mutating func put(_ keys: [Int], _ texts: [String?]) { for (key, text) in zip(keys, texts) { self.keys[key] = text } }

    mutating func undo() -> String {
        guard let last = past.last else { return "nothing" }
        guard last.keys.map({ keys[$0] }) == last.after else { return "changed" }
        put(last.keys, last.before)
        future.insert(past.removeLast(), at: 0)
        return "done"
    }
    mutating func redo() -> String {
        guard let next = future.first else { return "nothing" }
        guard next.keys.map({ keys[$0] }) == next.before else { return "changed" }
        put(next.keys, next.after)
        past.append(future.removeFirst())
        return "done"
    }
}

enum Wish: CustomStringConvertible {
    case put(Int, String, over: String?), remove(Int, seen: String), move(Int, Int, seen: String, there: String?), undo, redo
    /// By another program, straight into the file.
    case edit(Int, String)
    /// The first change is more than a day old, or all are.
    case aDayLater(all: Bool)

    var description: String {
        switch self {
        case .put(let key, let text, let over): "put \(text) on \(key) over \(over ?? "nothing")"
        case .remove(let key, let seen): "remove \(seen) from \(key)"
        case .move(let from, let to, let seen, let there): "move \(seen) from \(from) to \(to) where \(there ?? "nothing") is"
        case .undo: "undo"
        case .redo: "redo"
        case .edit(let key, let text): "another program writes \(text) on \(key)"
        case .aDayLater(let all): all ? "a day passes" : "a day passes for the first change"
        }
    }

    func should(_ truth: inout Truth) -> String {
        switch self {
        case .put(let key, let text, let over): return text == over ? "done" : truth.make([key], [over], [text])
        case .remove(let key, let seen): return truth.make([key], [seen], [nil])
        case .move(let from, let to, let seen, let there): return truth.make([from, to], [seen, there], [there, seen])
        case .undo: return truth.undo()
        case .redo: return truth.redo()
        case .edit(let key, let text): truth.keys[key] = text; return "done"
        case .aDayLater(let all):
            if all { (truth.past, truth.future) = ([], []) } else if !truth.past.isEmpty { truth.past.removeFirst() } else if !truth.future.isEmpty { truth.future.removeFirst() }
            return "done"
        }
    }

    func really(_ store: Store) -> String {
        let keys = Walk.keys
        do {
            switch self {
            case .put(let key, let text, let over): try store.put(text, on: keys[key], over: over)
            case .remove(let key, let seen): try store.remove(keys[key], seen: seen)
            case .move(let from, let to, let seen, let there): try store.move(keys[from], to: keys[to], seen: seen, there: there)
            case .undo: return try store.undo() == nil ? "nothing" : "done"
            case .redo: return try store.undo(redo: true) == nil ? "nothing" : "done"
            case .edit(let key, let text): Disk.it[store.path(keys[key])] = Contents.Node(bytes: Array(text.utf8), changed: Disk.now)
            case .aDayLater(let all):
                let records = Disk.it.names.keys.filter { $0.hasPrefix("/t/undo/0") }.sorted()
                for path in all ? records[...] : records.prefix(1) { Disk.it[path]!.changed -= 90_000 }
            }
            return "done"
        } catch { return (error as? Trouble)?.code ?? "\(error)" }
    }
}

struct Walk {
    static let keys = [Key(name: "Q")!, Key(name: "W")!]
    static let store = Store(home: "/t", old: "/old")
    private var known: [String: String] = [:]
    private(set) var looks = 0, runs = 0, cuts = 0

    /// What a person can get to see: the keys, and what they hold after each undo and each redo.
    static func outlook(_ truth: Truth) -> String {
        var all = "\(truth.keys)", back = truth, on = truth
        while true { let said = back.undo(); all += said == "done" ? " ← \(back.keys)" : " ← \(said)"; if said != "done" { break } }
        while true { let said = on.redo(); all += said == "done" ? " → \(on.keys)" : " → \(said)"; if said != "done" { break } }
        return all
    }
    mutating func outlook(_ contents: Contents) -> String {
        let essence = contents.essence
        if let known = known[essence] { return known }
        looks += 1
        func texts() -> [String?] { Walk.keys.map { key in do { return try Walk.store.read(key) } catch { return "unreadable" } } }
        Disk.use(contents)
        Disk.keepsStates = false
        do { _ = try Walk.store.open() } catch { return "can’t open" }
        var all = "\(texts())"
        let opened = Disk.it
        for (wish, arrow) in [(Wish.undo, "←"), (.redo, "→")] {
            Disk.use(opened)
            for _ in 0..<12 { let said = wish.really(Walk.store); all += said == "done" ? " \(arrow) \(texts())" : " \(arrow) \(said)"; if said != "done" { break } }
        }
        known[essence] = all
        return all
    }

    /// Every change that makes a difference here, with what was seen on the keys right or outdated.
    static func wishes(_ truth: Truth) -> [Wish] {
        var all: [Wish] = [.undo, .redo, .aDayLater(all: false), .aDayLater(all: true)]
        for key in keys.indices {
            let now = truth.keys[key], other = truth.keys[1 - key]
            for text in ["a", "b"] { all += [.put(key, text, over: now), .put(key, text, over: now == nil ? "c" : nil)] }
            all += [.remove(key, seen: now ?? "a"), .remove(key, seen: "c"), .edit(key, "c")]
            // Two keys with the same text can't be told apart, so trading those shows nothing.
            for there in [other, other == nil ? "c" : nil] where there != now ?? "a" { all.append(.move(key, 1 - key, seen: now ?? "a", there: there)) }
        }
        return all
    }

    /// Makes the change and looks at the disk after every call: whatever ends Tuck there, all is as before the change or as after it.
    mutating func take(_ wish: Wish, from start: Contents, _ before: Truth, way: String) -> [(Contents, Truth)] {
        var after = before
        let want = wish.should(&after), was = Walk.outlook(before), will = Walk.outlook(after)
        // What was asked for but didn't happen can still be had with redo, unless something else already waits there.
        var begun = before
        if before.future.isEmpty, after.past.count > before.past.count { begun.future = [after.past.last!] }
        let could = Walk.outlook(begun)
        Disk.use(start)
        Disk.keepsStates = true
        let said = wish.really(Walk.store), states = Disk.states, since = Disk.since, end = Disk.it, isDisk = switch wish { case .edit, .aDayLater: false; default: true }
        runs += 1
        // Once another program wrote there, nobody can tell whether a change that was cut off had happened. Tuck then takes it as made, and undo refuses.
        if case .edit = wish, outlook(end) != will, let cutOff = after.future.first, start.names.keys.contains(where: { $0.hasSuffix(".now") }) {
            (after.past, after.future) = (after.past + [cutOff], Array(after.future.dropFirst()))
            expect(outlook(end) == Walk.outlook(after), "\(way), \(wish): there is \(outlook(end)), not \(will) or \(Walk.outlook(after))")
            return [(end, after)]
        }
        expect(said == want, "\(way), \(wish): it said \(said), not \(want)")
        expect(outlook(end) == will, "\(way), \(wish): there is \(outlook(end)), not \(will)")
        var all = [(end, after)]
        guard isDisk else { return all }
        for (step, state) in states.enumerated() {
            for cut in [state, state.torn] {
                cuts += 1
                let found = outlook(cut)
                expect(found == was || found == will || found == could, "\(way), \(wish), ended after change \(step + 1) of \(states.count) on the disk: there is \(found), not \(was) or \(will)")
                all.append((cut, found == will ? after : found == was ? before : begun))
            }
        }
        if said == "done", will != was {
            for state in since { expect(outlook(state.torn) == will, "\(way), \(wish), a power cut after it was done: there is \(outlook(state.torn)), not \(will)") }
        }
        return all
    }

    /// Lets every single call go wrong in turn. What Tuck says then has to be true.
    mutating func trouble(_ wish: Wish, from start: Contents, _ before: Truth, way: String) {
        var after = before
        let want = wish.should(&after), was = Walk.outlook(before), will = Walk.outlook(after)
        Disk.keepsStates = false
        Disk.use(start)
        _ = wish.really(Walk.store)
        for (at, kind) in zip(1..., Disk.kinds) {
            for (name, what) in [("fails", MadeUpDisk.Trouble.fails(EIO))] + (kind.needsRoom ? [("finds the disk full", .full)] : []) + (kind.carries ? [("is interrupted", .interrupted), ("does half", .short)] : []) {
                Disk.use(start)
                Disk.trouble = (at, what)
                let said = wish.really(Walk.store)
                Disk.trouble = nil
                runs += 1
                let found = outlook(Disk.it), here = "\(way), \(wish), call \(at) \(name)"
                switch name {
                case "is interrupted", "does half": expect(said == want && found == will, "\(here): it said \(said), and there is \(found), not \(will)")
                default: expect(found == (said == want ? will : was), "\(here): it said \(said), but there is \(found), not \(said == want ? will : was)")
                }
            }
        }
    }

    /// Another copy of Tuck makes a whole change in the middle of this one. It has to look as if one came after the other.
    mutating func meanwhile(_ wish: Wish, _ others: [Wish], from start: Contents, _ before: Truth, way: String) {
        Disk.keepsStates = false
        Disk.use(start)
        _ = wish.really(Walk.store)
        // While this one has the lock, the other waits and gives up, whatever it wants.
        for (at, kind) in zip(1..., Disk.kinds) { for other in kind.isLocked ? others.suffix(1) : others[...] { meanwhile(wish, other, at, from: start, before, way: way) } }
    }
    private mutating func meanwhile(_ wish: Wish, _ other: Wish, _ at: Int, from start: Contents, _ before: Truth, way: String) {
        func both(_ one: Wish, _ two: Wish) -> (String, String, String) { var truth = before; let a = one.should(&truth), b = two.should(&truth); return (a, b, Walk.outlook(truth)) }
        let first = both(wish, other), second = both(other, wish)
        var theirs = "", alone = before
        Disk.use(start)
        Disk.trouble = (at, .meanwhile { theirs = other.really(Store(home: "/t", old: "/old")) })
        let mine = wish.really(Walk.store)
        runs += 1
        let found = outlook(Disk.it)
        let isFine = theirs == "busy" ? mine == wish.should(&alone) && found == Walk.outlook(alone) : (mine, theirs, found) == first || (theirs, mine, found) == second
        expect(isFine, "\(way), \(wish), and at call \(at) another copy does \(other): they said \(mine) and \(theirs), and there is \(found)")
    }

    static func disk(old: String? = nil, _ texts: [String] = []) -> Contents {
        var new = Contents()
        if let old { new["/old"] = Contents.Node(bytes: Array(old.utf8)) }
        for (key, text) in zip(keys, texts) {
            for folder in ["/t", "/t/keys"] where new[folder] == nil { new[folder] = Contents.Node(isFolder: true, changed: Disk.now) }
            new["/t/keys/\(key.name).txt"] = Contents.Node(bytes: Array(text.utf8), changed: Disk.now)
        }
        return new
    }

    /// Goes from one state to the next until `states` are known, nearest first. `kinds` of them, as different as can be, also get all the trouble there is.
    mutating func go(states: Int, kinds: Int) {
        // The two first keys are 1 and 2, so the first Tuck's texts aren't on Q and W, and must not be in the way.
        var queue: [(Contents, Truth, String)] = [(Walk.disk(old: #"[{"id":"1","text":"old"}]"#), Truth(keys: [nil, nil]), "from the first Tuck"), (Walk.disk(["a"]), Truth(keys: ["a", nil]), "a on Q")]
        var seen = Set(queue.map(\.0.essence)), at = 0, shapes = Set<String>()
        while at < queue.count, at < states {
            let (start, truth, way) = queue[at], isCutOff = start.names.keys.contains { $0.hasSuffix(".now") }
            let shape = "\(truth.keys.map { $0 == nil }) \(truth.past.isEmpty) \(truth.future.isEmpty) \(isCutOff) \(start["/t/keys"] == nil)"
            let isTroubled = shapes.count < kinds && shapes.insert(shape).inserted
            for wish in Walk.wishes(truth) {
                for (next, now) in take(wish, from: start, truth, way: way) where queue.count < states && seen.insert(next.essence).inserted { queue.append((next, now, "\(way), \(wish)")) }
                switch wish { case .edit, .aDayLater: continue; default: break }
                guard isTroubled else { continue }
                trouble(wish, from: start, truth, way: way)
                meanwhile(wish, [.undo, .redo, .remove(1, seen: truth.keys[1] ?? "a"), .move(0, 1, seen: truth.keys[0] ?? "a", there: truth.keys[1]), .put(0, "d", over: truth.keys[0])], from: start, truth, way: way)
            }
            at += 1
        }
        note("\(at) states, \(shapes.count) kinds, \(runs) changes, \(cuts) ends and power cuts, \(looks) disks looked at")
    }
}

func saving() {
    test("whatever ends, fails or happens meanwhile, no text is lost or on another key") {
        var walk = Walk()
        walk.go(states: number("STATES") ?? 100, kinds: number("KINDS") ?? 6)
    }
}
