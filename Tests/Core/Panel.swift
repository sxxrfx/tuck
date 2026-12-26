import Foundation

// What the panel does with each press. Drawing and real keys are the app's business, under Tests/App.

let texts = ["me@example.com", "https://www.example.com/meet/sam-and-robin", "Hi Sam,\n\nSee you.\n\nRobin", "+31 6 12345678", "12 Canal Street\n1011 AB Amsterdam", "NL00 BANK 0123 4567 89", "https://github.com/example/project/issues/new"]
func key(_ name: String) -> Key { Key(name: name)! }

/// An open panel on a Mac with these texts, on 1 to 5, Q and W.
private func panel(_ from: [String] = texts, more: [String: String] = [:]) -> Tuck {
    fresh(Dictionary(uniqueKeysWithValues: zip(Key.names, from)).merging(more) { $1 })
    return opened()
}
private func opened(byShortcut: Bool = true) -> Tuck {
    let tuck = Tuck()
    tuck.open(byShortcut: byShortcut, copied: nil)
    return tuck
}
private extension Tuck {
    func write(_ text: String, on name: String) { edit(key(name)); type(text); save() }
    var isPlain: Bool { screen == .keys && !note.isBad }
}

func panels() {
    test("a key copies its text, once, and the panel then closes") {
        let tuck = panel()
        var closes = 0
        tuck.isCopied = { closes += 1 }
        tuck.press(key("Q"))
        expect(Clipboard.text == texts[5] && Clipboard.isPrivate, "on the clipboard is \(Clipboard.text ?? "nothing")")
        expect(tuck.copied == key("Q") && closes == 1, "the key isn’t lit, or it closed \(closes) times")
        tuck.press(key("W")); tuck.undo()
        expect(Clipboard.text == texts[5] && closes == 1, "another press while it closes did something")
        tuck.open(byShortcut: true, copied: nil)
        tuck.press(key("3"))
        expect(Clipboard.text == texts[2], "a text of several lines isn’t whole")
        fresh(["Q": "one"])
        let late = opened()
        late.isCopied = { expect(false, "it closed without a text") }
        Disk.unlink("/t/keys/Q.txt")
        late.press(key("Q"))
        expect(Clipboard.text == nil && late.held[key("Q").index] == .empty, "a key that was emptied meanwhile still shows its text")
        fresh(["Q": "one"])
        let refused = opened()
        refused.isCopied = { expect(false, "it closed as if it had copied") }
        Clipboard.isBroken = true
        refused.press(key("Q"))
        expect(refused.note.isBad && refused.copied == nil, "macOS didn’t take the text and nobody was told")
    }

    test("a new text goes on the key that was pressed") {
        let tuck = panel()
        tuck.press(key("G"))
        expect(tuck.screen == .editing(key("G"), over: nil) && tuck.draft == "", "an empty key opens no empty box")
        tuck.type("first line\nsecond line “quoted” -- as typed")
        tuck.save()
        expect(file("G") == "first line\nsecond line “quoted” -- as typed", "the file holds \(file("G") ?? "nothing")")
        expect(tuck.screen == .keys && tuck.note == Tuck.Note(text: "Saved on G.", canUndo: true), "it says \(tuck.note)")
        tuck.undo()
        expect(file("G") == nil && tuck.note.text == "G is empty again.", "undo: \(tuck.note.text)")
        tuck.press(key("Z")); tuck.type(" \n"); tuck.save()
        expect(file("Z") == nil && tuck.screen == .editing(key("Z"), over: nil), "nothing but space was saved")
        tuck.home()
        expect(tuck.screen == .keys && tuck.draft == "" && file("Z") == nil, "Cancel saved something")
    }

    test("a changed text replaces the old one, and undo brings that back") {
        let tuck = panel()
        tuck.press(key("Q"), shift: true)
        expect(tuck.screen == .editing(key("Q"), over: texts[5]) && tuck.draft == texts[5] && !tuck.isUnfinished, "⇧Q doesn’t open Q’s text")
        tuck.type("NL99 NEW")
        expect(tuck.isUnfinished, "changed words don’t count as unfinished")
        tuck.save()
        expect(file("Q") == "NL99 NEW", "the file holds \(file("Q") ?? "nothing")")
        tuck.undo()
        expect(file("Q") == texts[5] && tuck.note.text == "Q is “\(texts[5])” again.", "undo: \(tuck.note.text)")
        tuck.edit(key("Q")); tuck.save()
        expect(tuck.screen == .keys && tuck.note == Tuck.Note(), "saving the same words says \(tuck.note)")
        tuck.edit(key("Q")); tuck.type("x"); tuck.home()
        expect(file("Q") == texts[5] && !tuck.isUnfinished, "Esc doesn’t keep the old text")
    }

    test("words that aren’t saved survive closing, settings and undo") {
        let tuck = panel()
        tuck.edit(key("3")); tuck.type("unfinished")
        for (name, act) in [("closing", { tuck.closed(); tuck.open(byShortcut: true, copied: nil) }), ("⌘,", { tuck.toggleSettings() }), ("⌘Z", { tuck.undo() }), ("Move", { tuck.startMoving() }), ("another copy", { tuck.look() })] as [(String, () -> Void)] {
            act()
            expect(tuck.draft == "unfinished" && tuck.screen == .editing(key("3"), over: texts[2]), "\(name) lost them")
        }
        tuck.toggleSettings()
        expect(tuck.note == Tuck.Note(text: "Save this text or cancel it first.", isBad: true), "it doesn’t say why: \(tuck.note)")
        tuck.home(); tuck.edit(key("3")); tuck.open(byShortcut: true, copied: nil)
        expect(tuck.screen == .keys, "an open text without changes stays open")
    }

    test("what was copied elsewhere is offered, and nothing private or already here") {
        let tuck = panel()
        Clipboard.text = "copied elsewhere\n"
        tuck.press(key("G"))
        expect(tuck.draft == "copied elsewhere", "the box holds “\(tuck.draft)”")
        tuck.type("typed"); tuck.useCopied()
        expect(tuck.draft == "copied elsewhere", "the button doesn’t bring it back")
        tuck.home(); tuck.press(key("1"), shift: true)
        expect(tuck.draft == texts[0], "a text that is there was replaced unasked")
        tuck.home()
        for (name, set) in [("a private one", { Clipboard.isPrivate = true }), ("one that is on a key", { Clipboard.text = texts[1] }), ("one that macOS would ask for", { Copied.isOpen = false }), ("space", { Clipboard.text = " \n" })] as [(String, () -> Void)] {
            (Clipboard.text, Clipboard.isPrivate, Copied.isOpen) = ("elsewhere", false, true)
            set()
            tuck.press(key("G"))
            expect(tuck.draft == "", "\(name) is offered")
            tuck.home()
        }
    }

    test("a deleted text comes back to its own key") {
        var tuck = panel()
        tuck.edit(key("Q")); tuck.remove()
        expect(file("Q") == nil && tuck.note == Tuck.Note(text: "Deleted “\(texts[5])”.", canUndo: true), "it says \(tuck.note)")
        tuck = opened() // Tuck was closed in between.
        tuck.undo()
        expect(file("Q") == texts[5], "undo after a new start doesn’t bring it back")
        tuck.undo(redo: true)
        expect(file("Q") == nil, "⇧⌘Z doesn’t delete it again")
        tuck.write("something else", on: "Q")
        tuck.undo(); tuck.undo()
        expect(file("Q") == texts[5], "a key that was used again: \(file("Q") ?? "nothing")")
        tuck.undo()
        expect(tuck.note.text == "There is nothing to undo." && !tuck.note.isBad, "at the end it says \(tuck.note.text)")
        tuck.undo(redo: true); tuck.undo(redo: true); tuck.undo(redo: true)
        expect(tuck.note.text == "There is nothing to do again." && file("Q") == "something else", "redo to the end says \(tuck.note.text)")
        tuck.press(key("B")); tuck.remove()
        expect(tuck.screen == .editing(key("B"), over: nil), "an empty key can be deleted")
        for (hours, isBack) in [(23, true), (25, false)] {
            tuck = panel()
            tuck.edit(key("Q")); tuck.remove()
            Disk.now += hours * 3600
            tuck = opened(); tuck.undo()
            expect((file("Q") == texts[5]) == isBack, "\(hours) hours later, undo \(isBack ? "doesn’t bring it back" : "still brings it back")")
        }
    }

    test("a text moves to an empty key and trades places with another") {
        let tuck = panel()
        tuck.edit(key("Q")); tuck.startMoving()
        expect(tuck.screen == .moving(key("Q"), texts[5]) && tuck.note.text == "Press the key it should move to. Now on Q.", "it says \(tuck.note.text)")
        tuck.press(key("B"))
        expect(file("Q") == nil && file("B") == texts[5] && tuck.note == Tuck.Note(text: "Moved to B.", canUndo: true), "it says \(tuck.note)")
        tuck.undo()
        expect(file("Q") == texts[5] && file("B") == nil && tuck.note.text == "Q and B are back.", "undo says \(tuck.note.text)")
        tuck.edit(key("Q")); tuck.startMoving(); tuck.press(key("W"))
        expect(file("Q") == texts[6] && file("W") == texts[5] && tuck.note == Tuck.Note(text: "Swapped Q and W.", canUndo: true), "it says \(tuck.note)")
        tuck.undo()
        for act in [{ tuck.home() }, { tuck.press(key("4")) }] { // Esc, or the key it is on
            tuck.edit(key("4")); tuck.startMoving(); act()
            expect(tuck.screen == .keys && tuck.note == Tuck.Note() && file("4") == texts[3], "moving nowhere says \(tuck.note)")
        }
        tuck.press(key("B")); tuck.startMoving()
        expect(tuck.screen == .editing(key("B"), over: nil), "an empty key can be moved")
    }

    test("a text that can’t be saved says why and keeps the words") {
        let tuck = panel()
        func says(_ start: String, _ name: String) { expect(tuck.note.isBad && tuck.note.text.hasPrefix(start), "\(name): it says “\(tuck.note.text)”") }
        tuck.write(texts[1], on: "1")
        says("This text is already on 2.", "twice")
        expect(file("1") == texts[0], "it is there twice")
        tuck.type("new words")
        try Place.store.put("by another copy", on: key("1"), over: texts[0])
        tuck.save()
        says("Meanwhile 1 got “by another copy”. Save again to replace it.", "meanwhile")
        expect(file("1") == "by another copy" && tuck.draft == "new words", "it wrote over it, or lost the words")
        tuck.save()
        expect(file("1") == "new words", "saving again doesn’t replace it")
        tuck.edit(key("1")); tuck.type("newer")
        try Place.store.remove(key("1"), seen: "new words")
        tuck.save()
        says("Meanwhile 1 was emptied. Save again to put this on it.", "emptied")
        tuck.save()
        expect(file("1") == "newer", "saving again doesn’t put it there")
        tuck.edit(key("1")); tuck.type(texts[1]); try Place.store.remove(key("2"), seen: texts[1]); tuck.save()
        expect(file("1") == texts[1], "a text that left its other key can’t be saved")
        tuck.write("caf\u{e9}", on: "5"); tuck.write("cafe\u{301}", on: "4")
        expect(file("4").map { $0.isExactly("cafe\u{301}") } == true, "two texts that only look the same count as one")
        for (why, start) in [(ENOSPC, "Your disk is full"), (EROFS, "Tuck isn’t allowed to write"), (EACCES, "Tuck isn’t allowed to write"), (EIO, "Saving failed, so nothing was changed.")] {
            tuck.edit(key("3")); tuck.type("not yet")
            Disk.calls = 0
            Disk.trouble = (0, .never(why))
            tuck.save()
            Disk.trouble = nil
            says(start, "error \(why)")
            tuck.closed(); tuck.open(byShortcut: true, copied: nil)
            expect(tuck.draft == "not yet" && file("3") == texts[2], "error \(why): the words are gone or half saved")
            tuck.home()
        }
        tuck.write("at last", on: "3")
        expect(file("3") == "at last", "with room again it still isn’t saved")
        tuck.write(String(repeating: "x", count: 1_000_001), on: "A")
        says("This text is too long", "1 MB")
    }

    test("the keys show what other programs do to the files") {
        let tuck = panel()
        func other(_ name: String, _ bytes: [UInt8]?) { Disk.it["/t/keys/\(name).txt"] = bytes.map { Contents.Node(bytes: $0, changed: Disk.now) }; tuck.look() }
        other("W", Array("\nfrom an editor\n\n".utf8))
        expect(tuck.held[key("W").index] == .text("from an editor"), "an editor’s text shows as \(tuck.held[key("W").index])")
        other("W", nil)
        expect(tuck.held[key("W").index] == .empty, "a file that is gone still shows")
        other("W", Array(" \n".utf8))
        expect(tuck.held[key("W").index] == .empty, "a blank file isn’t an empty key")
        let odd: [UInt8] = [0xff, 0xfe, 0x41]
        other("E", odd)
        expect(tuck.held[key("E").index] == .unreadable, "a file that isn’t text shows as \(tuck.held[key("E").index])")
        for act in [{ tuck.press(key("E")) }, { tuck.press(key("E"), shift: true) }, { tuck.edit(key("E")) }] {
            act()
            expect(tuck.screen == .keys && tuck.note.isBad && tuck.note.text.contains("isn’t text that Tuck can read"), "pressing it says \(tuck.note.text)")
        }
        tuck.edit(key("Q")); tuck.startMoving(); tuck.press(key("E"))
        tuck.move(key("Q"), texts[5], to: key("E"), .unreadable)
        expect(Disk.it["/t/keys/E.txt"]?.bytes == odd && file("Q") == texts[5], "a file that Tuck can’t read was moved or written over")
    }

    test("the first Tuck’s texts arrive in their order, once, and its file stays as it is") {
        fresh(old: texts)
        let before = Disk.it.text("/old")
        var tuck = opened()
        expect(Key.all.prefix(7).map { file($0.name) } == texts && file("E") == nil, "they are on other keys")
        expect(tuck.note.text == "Your 7 texts from the old Tuck are here." && tuck.note.more == "In the same order. ⌥T opens this in any app.", "it says \(tuck.note)")
        tuck = opened()
        expect(tuck.note == Tuck.Note(), "it says so again")
        fresh(old: (0..<23).map { "text \($0)" })
        tuck = opened()
        expect(tuck.note.text == "Your 20 texts from the old Tuck are here." && tuck.note.more == "3 more found no free key and are still in its file.", "too many: it says \(tuck.note)")
        tuck.edit(key("Q")); tuck.remove(); tuck.toggleSettings()
        expect(tuck.missing == 4, "settings count \(tuck.missing) that aren’t here")
        tuck.bringOver()
        expect(file("Q") == "text 5" && tuck.note.text == "1 text from the old Tuck came over. 3 more found no free key.", "it says \(tuck.note.text)")
        for half in ["", "{", "{}", "[3]", #"[{"id":"1"}]"#, #"[{"id": "1", "text": "half"#] {
            fresh()
            Disk.it["/old"] = Contents.Node(bytes: Array(half.utf8))
            tuck = opened()
            expect(tuck.screen == .unreadable && !Disk.exists("/t/keys"), "a broken file “\(half)” shows \(tuck.screenName)")
            tuck.showFiles()
            expect(Place.shown == "/old", "Finder shows \(Place.shown ?? "nothing")")
            tuck.start(empty: false)
            expect(tuck.screen == .unreadable && tuck.note.isBad, "trying again changes the screen to \(tuck.screenName)")
            tuck.start(empty: true)
            expect(tuck.screen == .keys && Disk.exists("/t/keys") && Disk.it.text("/old") == half, "starting empty: \(tuck.screenName)")
        }
        fresh(old: ["whole"])
        tuck = opened()
        expect(file("1") == "whole" && tuck.note.text == "Your text from the old Tuck is here." && before?.isEmpty == false, "it says \(tuck.note.text)")
        fresh(old: ["a", " a ", "", "b", "a \u{301}"])
        tuck = opened()
        expect(["1", "2", "3", "4"].map(file) == ["a", "b", "a \u{301}", nil], "doubles and empty ones take keys")
    }

    test("another shortcut is taken only when it is free") {
        let tuck = panel()
        tuck.toggleSettings()
        let new = Shortcut(code: 3, held: Shortcut.command | Shortcut.option), other = Shortcut(code: 5, held: Shortcut.control)
        tuck.record()
        expect(tuck.isRecording && Hotkeys.listening == nil, "Tuck still listens to ⌥T while it waits for new keys")
        tuck.record(new)
        expect(tuck.shortcut == new && Hotkeys.listening == new && Settings.now.shortcut == new && !tuck.isRecording, "the new one isn’t in use")
        Shortcut.taken = [other]
        tuck.record(); tuck.record(other)
        expect(tuck.shortcut == new && Hotkeys.listening == new && tuck.note == Tuck.Note(text: "⌃G is used by another app, so ⌥⌘F stays.", isBad: true), "it says \(tuck.note)")
        for (name, leave) in [("Esc", { tuck.record(nil) }), ("Stop", { tuck.record() }), ("Done", { tuck.home() }), ("closing", { tuck.closed() }), ("the same keys", { tuck.record(new) })] as [(String, () -> Void)] {
            tuck.record(); leave()
            expect(!tuck.isRecording && Hotkeys.listening == new && tuck.shortcut == new, "\(name) leaves Tuck without its shortcut")
        }
        Shortcut.taken = [new]
        tuck.open(byShortcut: false, copied: nil)
        expect(tuck.note.isBad && tuck.note.text == "⌥⌘F belongs to another app. Choose another shortcut in Settings.", "opened without it, Tuck says \(tuck.note.text)")
        tuck.open(byShortcut: true, copied: nil)
        expect(tuck.note == Tuck.Note() && Hotkeys.listening == new, "opened by it, Tuck says \(tuck.note.text)")
    }

    test("the switches in Settings are kept") {
        let tuck = panel()
        tuck.toggleSettings()
        tuck.togglePocket(); expect(tuck.settings.pocket && Settings.now.pocket, "the pocket isn’t on")
        tuck.togglePocket(); expect(!tuck.settings.pocket && !Settings.now.pocket, "the pocket isn’t off")
        tuck.toggleLogin(); expect(Login.isOn, "login isn’t on")
        tuck.toggleLogin(); expect(!Login.isOn, "login isn’t off")
        Login.isRefused = true
        tuck.toggleLogin(); expect(!Login.isOn && tuck.note.isBad, "macOS refused and nobody was told")
        Disk.calls = 0
        Disk.trouble = (0, .never(ENOSPC))
        tuck.togglePocket()
        Disk.trouble = nil
        expect(!tuck.settings.pocket && !Settings.now.pocket && tuck.note.isBad, "a switch that wasn’t saved shows as on")
        tuck.showFiles()
        expect(Place.shown == "/t/keys/1.txt" && tuck.note.text == "Finder would show /t/keys/1.txt", "Finder shows \(Place.shown ?? "nothing")")
        tuck.toggleSettings(); expect(tuck.screen == .keys, "⌘, doesn’t go back")
        for nonsense in [#"{"shortcut":{"code":-1,"held":0},"pocket":false}"#, #"{"shortcut":{"code":70000,"held":2048},"pocket":false}"#, #"{"shortcut":{"code":5,"held":0},"pocket":false}"#, "{", ""] {
            Disk.it["/t/settings.json"] = Contents.Node(bytes: Array(nonsense.utf8))
            expect(opened().shortcut == .usual, "settings that make no sense take ⌥T away: \(nonsense)")
        }
        Place.store = Store(home: "/t", old: "/old")
        Disk.it["/t/settings.json"] = Contents.Node(bytes: Array(#"{"shortcut":{"code":3,"held":256},"pocket":false}"#.utf8))
        tuck.reload(); expect(Hotkeys.listening == Shortcut(code: 3, held: 256), "a change from the command line isn’t followed")
    }

    test("whatever is pressed, in any order: what the panel says is what happened") {
        var random = Dice(seed: UInt64(number("SEED") ?? 1))
        for round in 0..<(number("ROUNDS") ?? 60) {
            var way: [String] = []
            let tuck = panel(Array(texts.prefix(random.upTo(7))))
            for _ in 0..<40 {
                let was = Key.all.map { file($0.name) }, seen = tuck.held, draft = tuck.draft, screen = tuck.screen, wasUnfinished = tuck.isUnfinished
                let one = Key.all[random.upTo(8)], act = random.upTo(16)
                if act == 13 { Disk.calls = 0; Disk.trouble = (1 + random.upTo(40), .fails(EIO)) }
                let words = ["one", "two", "three", texts[0], " "][random.upTo(5)]
                way.append(["press \(one.name)", "⇧\(one.name)", "type “\(words)”", "save", "remove", "move", "undo", "redo", "esc", "settings", "close and open", "another copy puts “\(words)” on \(one.name)", "copied elsewhere", "save, and a call fails", "save", "use copied"][act])
                switch act {
                case 0: tuck.press(one)
                case 1: tuck.press(one, shift: true)
                case 2: if case .editing = tuck.screen { tuck.type(words) }
                case 3, 13, 14: tuck.save()
                case 4: tuck.remove()
                case 5: tuck.startMoving()
                case 6: tuck.undo()
                case 7: tuck.undo(redo: true)
                case 8: tuck.home()
                case 9: tuck.toggleSettings()
                case 10: tuck.closed(); tuck.open(byShortcut: true, copied: nil)
                case 11: try? Place.store.put(words, on: one, over: Place.store.read(one))
                case 12: (Clipboard.text, Clipboard.isPrivate) = (words, false)
                default: if case .editing = tuck.screen { tuck.useCopied() }
                }
                Disk.trouble = nil
                let now = Key.all.map { file($0.name) }, here = "seed \(number("SEED") ?? 1), round \(round): \(way.joined(separator: ", "))"
                if act == 11 { continue }
                expect(!tuck.note.isBad || now == was, "\(here): it says “\(tuck.note.text)”, but the keys changed")
                expect(now == was || !tuck.note.text.isEmpty, "\(here): the keys changed and it says nothing")
                if tuck.screen == .keys, screen != .keys || now != was { expect(tuck.held == now.map { $0.map(Tuck.Held.text) ?? .empty }, "\(here): the keys don’t show what is on them") }
                if wasUnfinished, now == was, ![2, 8, 15].contains(act) { expect(tuck.draft == draft && tuck.isUnfinished || tuck.draft == draft, "\(here): the words “\(draft)” are gone") }
                if tuck.note.canUndo, now != was {
                    let copy = opened()
                    let kept = Disk.it
                    copy.undo()
                    expect(Key.all.map { file($0.name) } == was, "\(here): undo doesn’t bring back what was there")
                    Disk.it = kept
                }
                if tuck.copied != nil { expect(Clipboard.text != nil && seen.contains(.text(Clipboard.text!)), "\(here): on the clipboard is \(Clipboard.text ?? "nothing")"); tuck.open(byShortcut: true, copied: nil) }
            }
        }
    }
}

/// The same numbers for the same seed, on every Mac.
struct Dice {
    var state: UInt64
    init(seed: UInt64) { state = seed &* 0x9E37_79B9_7F4A_7C15 | 1 }
    mutating func upTo(_ end: Int) -> Int {
        state ^= state << 13; state ^= state >> 7; state ^= state << 17
        return Int(state % UInt64(end))
    }
}
