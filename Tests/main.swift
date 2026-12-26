// Tests of the saving core. Run with scripts/test.sh. Everything happens in a temporary folder.
import Darwin
import Foundation

var failed = 0, passed = 0
func check(_ what: String, _ fine: Bool, line: Int = #line) {
    if fine { passed += 1 } else { failed += 1; print("FAILED line \(line): \(what)") }
}
func code(_ body: () throws -> Void) -> String {
    do { try body(); return "none" } catch let trouble as Trouble { return trouble.code } catch { return "\(error)" }
}

let area = NSTemporaryDirectory() + "tuck-tests-\(getpid())"
var made = 0
func fresh(old: String? = nil) -> Store {
    made += 1
    try! FileManager.default.createDirectory(atPath: area, withIntermediateDirectories: true)
    let file = old.map { text in let path = "\(area)/old-\(made).json"; try! Data(text.utf8).write(to: URL(fileURLWithPath: path)); return path }
    return Store(home: "\(area)/home-\(made)", old: file ?? "\(area)/none.json")
}
func key(_ name: String) -> Key { Key(name: name)! }
func texts(_ store: Store) -> [String?] { Key.all.map { try! store.read($0) } }
func json(_ texts: [String]) -> String { String(decoding: try! JSONEncoder().encode(texts.map { ["id": UUID().uuidString, "text": $0] }), as: UTF8.self) }

// What is kept of a text
check("one line loses the spaces around it", "  me@example.com \n".tidy == "me@example.com")
check("several lines keep their indentation", "\n\n    if a {\n    }\n\n".tidy == "    if a {\n    }")
check("nothing but space is no text", " \n\t ".tidy == "")
check("a space that carries an accent is part of the text", "caf\u{e9} \u{301} ".tidy.isExactly("caf\u{e9} \u{301}") && "\u{a0}\u{308}".tidy.isExactly("\u{a0}\u{308}"))
check("a link is shown without its beginning", "https://www.example.com/a".plain == "example.com/a")
check("a long text is cut for its name", String(repeating: "a", count: 99).brief(60).count == 61)

// Putting, changing, deleting, moving
do {
    let s = fresh()
    try s.put("one", on: key("Q"), over: nil)
    check("a text is on its key", try s.read(key("Q")) == "one")
    check("an occupied key isn't overwritten by a new text", code { try s.put("two", on: key("Q"), over: nil) } == "changed")
    check("a text that changed meanwhile isn't overwritten", code { try s.put("two", on: key("Q"), over: "zero") } == "changed")
    check("a text that changed meanwhile isn't deleted", code { try s.remove(key("Q"), seen: "zero") } == "changed")
    check("a text that changed meanwhile isn't moved", code { try s.move(key("Q"), to: key("W"), seen: "zero", there: nil) } == "changed")
    check("the text is still there after all that", texts(s).compactMap { $0 } == ["one"])
    try s.put("two", on: key("Q"), over: "one")
    try s.move(key("Q"), to: key("W"), seen: "two", there: nil)
    check("a moved text left its old key", try s.read(key("Q")) == nil && s.read(key("W")) == "two")
    try s.put("five", on: key("5"), over: nil)
    try s.move(key("5"), to: key("W"), seen: "five", there: "two")
    check("two texts trade keys", try s.read(key("5")) == "two" && s.read(key("W")) == "five")
    check("an empty text isn't saved", code { try s.put(" \n", on: key("A"), over: nil) } == "empty")
    check("a text over 1 MB isn't saved", code { try s.put(String(repeating: "a", count: 1_000_001), on: key("A"), over: nil) } == "long")
    let big = String(repeating: "é", count: 500_000)
    try s.put(big, on: key("A"), over: nil)
    check("a text of 1 MB is", try s.read(key("A")) == big)
}
do {
    let s = fresh()
    for text in ["👩‍👩‍👧‍👦🇮🇱", "שלום עולם", "a\r\nb\tc", "e\u{301}", "\u{e9}", "nul\0nul"] {
        let before = try s.read(key("E"))
        try s.put(text, on: key("E"), over: before)
        check("kept byte for byte: \(text)", try s.read(key("E"))!.isExactly(text))
    }
}

// Undo and redo
do {
    let s = fresh()
    check("nothing to undo at first", try s.undo() == nil)
    try s.put("one", on: key("Q"), over: nil)
    try s.put("two", on: key("W"), over: nil)
    try s.put("one b", on: key("Q"), over: "one")
    try s.move(key("Q"), to: key("W"), seen: "one b", there: "two")
    try s.remove(key("W"), seen: "one b")
    var states = [texts(s)]
    let again = Store(home: s.home, old: s.old)
    while try again.undo() != nil { states.append(texts(s)) }
    check("each change is taken back, also by another copy", states.count == 6 && states.last!.allSatisfy { $0 == nil } && states[1][key("W").index] == "one b" && states[2][key("Q").index] == "one b")
    var back = [texts(s)]
    while try again.undo(redo: true) != nil { back.append(texts(s)) }
    check("and made again in the same order", back == states.reversed())

    try s.put("new", on: key("W"), over: nil)
    try Data("by hand".utf8).write(to: URL(fileURLWithPath: s.path(key("W"))))
    check("undo doesn't touch a text it doesn't know", code { _ = try s.undo() } == "changed" && (try! s.read(key("W"))) == "by hand")
}

// Undo and redo after Tuck was ended while the keys changed. steps.py does the same to the real program.
do {
    let q = key("Q"), w = key("W"), g = key("G")
    func ended(_ number: Int, _ was: String, _ body: (Store) throws -> Void) rethrows -> Store {
        let s = fresh(), record = s.home + "/undo/00000000\(number)"
        try body(s)
        check("there is such a record", rename(record + was, record + ".now") == 0)
        return s
    }
    var s = try ended(2, ".done") { s in try s.put("one", on: q, over: nil); try s.put("two", on: w, over: nil); unlink(s.path(w)) }
    try s.put("three", on: g, over: nil); _ = try s.undo()
    check("redo skips a change that was never made", try s.undo(redo: true)?.keys == ["G"] && s.read(w) == nil && s.read(g) == "three")

    s = try ended(2, ".undone") { s in try s.put("one", on: q, over: nil); try s.put("two", on: w, over: nil); _ = try s.undo() }
    try s.put("three", on: g, over: nil); _ = try s.undo()
    check("undo skips one that was taken back", try s.undo()?.keys == ["Q"])

    s = try ended(2, ".done") { s in try s.put("one", on: q, over: nil); try s.remove(q, seen: "one"); _ = try s.undo(); _ = try s.undo(redo: true) }
    try s.put("three", on: g, over: nil); _ = try s.undo(); _ = try s.undo()
    check("a deleted text comes back", try s.read(q) == "one")

    s = try ended(2, ".done") { s in try s.put("one", on: q, over: nil); _ = try s.undo(); try s.put("two", on: w, over: nil); unlink(s.path(w)) }
    check("a new change that was never made doesn’t end what can be made again", try s.undo(redo: true)?.keys == ["Q"] && s.undo(redo: true)?.keys == nil && s.read(w) == nil)

    s = try ended(1, ".undone") { s in try s.put("one", on: q, over: nil); try s.move(q, to: w, seen: "one", there: nil); _ = try s.undo(); _ = try s.undo() }
    check("nothing is left to take back", try s.undo() == nil && s.read(q) == nil && s.read(w) == nil)
    check("and redo makes both again, in their order", try s.undo(redo: true)?.keys == ["Q"] && s.undo(redo: true)?.keys == ["Q", "W"] && s.read(w) == "one")
}

do {
    let s = fresh()
    try s.put("one", on: key("Q"), over: nil)
    try s.remove(key("Q"), seen: "one")
    try s.put("two", on: key("Q"), over: nil)
    _ = try s.undo(); _ = try s.undo()
    check("a deleted text comes back to its own key, after what came there later is taken back", try s.read(key("Q")) == "one")
    let records = s.home + "/undo"
    for name in Files.list(records) { var times = [timeval(tv_sec: time(nil) - 90_000, tv_usec: 0), timeval(tv_sec: time(nil) - 90_000, tv_usec: 0)]; utimes("\(records)/\(name)", &times) }
    check("a day later there is nothing to undo", try s.undo() == nil && Files.list(records).isEmpty)
    check("and the text is still there", try s.read(key("Q")) == "one")
}

// Files in the folder for undo that aren't Tuck's
do {
    let s = fresh()
    try s.put("one", on: key("Q"), over: nil); _ = try s.undo()
    for name in [".DS_Store", "999999999", "999999999.done"] { try Data().write(to: URL(fileURLWithPath: "\(s.home)/undo/\(name)")) }
    unlink(s.home + "/undo/999999999.done")
    check("a file of Finder doesn’t stop redo", try s.undo(redo: true)?.keys == ["Q"] && s.read(key("Q")) == "one")
    try s.put("two", on: key("W"), over: nil)
    check("nor does a number stop the next change", try s.undo()?.keys == ["W"] && access(s.home + "/undo/.DS_Store", F_OK) == 0)
}

// Files that people or programs changed
do {
    let s = fresh()
    try s.put("one", on: key("Q"), over: nil)
    try Data([0xff, 0xfe, 0x41]).write(to: URL(fileURLWithPath: s.path(key("Q"))))
    check("a file that isn't text is reported", code { _ = try s.read(key("Q")) } == "unreadable")
    check("and never written over", code { try s.put("two", on: key("Q"), over: nil) } == "unreadable" && FileManager.default.contents(atPath: s.path(key("Q"))) == Data([0xff, 0xfe, 0x41]))
    try Data(" \n".utf8).write(to: URL(fileURLWithPath: s.path(key("W"))))
    try s.put("two", on: key("W"), over: nil)
    check("a blank file counts as an empty key", try s.read(key("W")) == "two")
    try Data("\n  by hand\n\n".utf8).write(to: URL(fileURLWithPath: s.path(key("E"))))
    check("a file from an editor is tidied when read", try s.read(key("E")) == "by hand")
}

// The first Tuck's file
do {
    let fourteen = (1...14).map { "text \($0)" }
    let s = fresh(old: json(fourteen)), before = try Data(contentsOf: URL(fileURLWithPath: s.old!))
    check("fourteen texts arrive", try s.open() == Store.Arrival(brought: 14, left: 0))
    check("in the same order", texts(s) == fourteen + Array(repeating: nil, count: 6))
    check("only once", try s.open() == nil && s.bringOver() == Store.Arrival(brought: 0, left: 0))
    try s.remove(key("3"), seen: "text 3")
    check("what is missing can be brought again", try s.missing() == ["text 3"] && s.bringOver() == Store.Arrival(brought: 1, left: 0) && s.read(key("3")) == "text 3")
    check("the old file is as it was", try Data(contentsOf: URL(fileURLWithPath: s.old!)) == before)

    let many = fresh(old: json((1...23).map { "text \($0)" }))
    check("more than twenty: the rest is counted", try many.open() == Store.Arrival(brought: 20, left: 3) && many.missing() == ["text 21", "text 22", "text 23"])
    check("and stays in the old file while no key is free", try many.bringOver() == Store.Arrival(brought: 0, left: 3))
    let odd = fresh(old: json(["a \u{301}", "\u{a0}\u{308}", "third"]))
    check("a text that ends in a space with an accent arrives whole", try odd.open()?.brought == 3 && zip(texts(odd), ["a \u{301}", "\u{a0}\u{308}", "third"]).allSatisfy { $0?.isExactly($1) == true })
    let half = fresh(old: json(["one", "two"]))
    _ = try half.open(ignoringOld: true)
    try Data([0xff, 0xfe]).write(to: URL(fileURLWithPath: half.path(key("1"))))
    check("a file that can’t be read doesn’t stop the others from being brought", (try? half.bringOver()) == Store.Arrival(brought: 2, left: 0) && (try? half.read(key("3"))) == "two")
    let double = fresh(old: json(["a", " a ", "", "b"]))
    check("doubles and empty entries take no key", try double.open() == Store.Arrival(brought: 2, left: 0) && texts(double).compactMap { $0 } == ["a", "b"])
    check("no old file means empty keys", try fresh().open() == Store.Arrival())
    for bad in ["", "[{\"id\":\"1\",\"text\":\"a\"}", "{}", "[{\"id\":\"1\"}]", "[3]"] {
        let s = fresh(old: bad)
        check("a broken old file stops the move: \(bad)", code { _ = try s.open() } == "old" && code { try s.put("new", on: key("Q"), over: nil) } == "old" && access(s.home + "/keys", F_OK) != 0)
        check("until the user starts empty", try s.open(ignoringOld: true) == Store.Arrival() && Files.read(s.old!) == bad)
    }
}

// Two copies at once, and a write that fails
do {
    let s = fresh()
    _ = try s.open()
    DispatchQueue.concurrentPerform(iterations: 8) { worker in
        let mine = Store(home: s.home, old: s.old)
        for round in 0..<25 { for key in Key.all where code({ try mine.put("\(worker) \(round)", on: key, over: nil) }) == "none" { return } }
    }
    check("eight copies at once each get a key of their own", Set(texts(s).compactMap { $0?.split(separator: " ").first }).count == 8 && texts(s).compactMap { $0 }.count == 8)

    let full = fresh()
    try full.put("one", on: key("Q"), over: nil)
    signal(SIGXFSZ, SIG_IGN)
    var was = rlimit(); getrlimit(RLIMIT_FSIZE, &was)
    var small = rlimit(rlim_cur: 1000, rlim_max: was.rlim_max); setrlimit(RLIMIT_FSIZE, &small)
    let long = String(repeating: "x", count: 5000)
    check("a write that fails halfway is an error", code { try full.put(long, on: key("Q"), over: "one") } == "disk" && code { try full.put(long, on: key("W"), over: nil) } == "disk")
    try full.put("two", on: key("E"), over: nil); _ = try full.undo()
    check("and a third time", code { try full.put(long, on: key("R"), over: nil) } == "disk")
    setrlimit(RLIMIT_FSIZE, &was)
    check("what was taken back before can still be made again", try full.undo(redo: true)?.keys == ["E"] && full.read(key("E")) == "two")
    _ = try full.undo()
    check("and changes nothing", texts(full).compactMap { $0 } == ["one"] && Files.list(full.home).filter { $0 == "new" }.isEmpty)
    _ = try full.undo()
    check("undo then takes back the change before it", texts(full).allSatisfy { $0 == nil })
}

try? FileManager.default.removeItem(atPath: area)
print("\(passed) passed, \(failed) failed")
exit(failed == 0 ? 0 : 1)
