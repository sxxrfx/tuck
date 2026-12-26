import Foundation

// Texts, letters and the command line.

private func said(_ words: String...) -> [String: Any] {
    let line = Commands.said(words)
    guard let answer = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any] else { expect(false, "\(words) says something that isn’t JSON: \(line)"); return [:] }
    return answer
}
private func error(_ words: String...) -> String? {
    let answer = Commands.said(words)
    guard answer.hasPrefix("{\"ok\":false") else { return nil } // Scripts look only at the beginning.
    return (try? JSONSerialization.jsonObject(with: Data(answer.utf8)) as? [String: Any])?["error"] as? String
}

func words() {
    test("a text loses the space around it and nothing else") {
        let parts = [" ", "\n", "\t", "\r\n", "a", "é", "e\u{301}", " \u{301}", "\u{a0}", "\u{a0}\u{308}", "👩‍👩‍👧‍👦", "שלום", "\0"]
        var dice = Dice(seed: UInt64(number("SEED") ?? 1))
        func isBlank(_ text: Substring) -> Bool { text.allSatisfy { $0.unicodeScalars.allSatisfy(\.properties.isWhitespace) } }
        for round in 0..<3000 {
            if round % 50 == 0 { fresh() }
            let text = (0..<dice.upTo(9)).map { _ in parts[dice.upTo(parts.count)] }.joined(), tidy = text.tidy, all = Array(text.utf8), kept = Array(tidy.utf8)
            if isBlank(text[...]) { expect(tidy.isEmpty, "\(text.debugDescription) isn’t empty"); continue }
            // Everything before and after what is kept is blank, and what is kept is there byte for byte.
            let at = (0...(all.count - kept.count)).filter { Array(all[$0..<$0 + kept.count]) == kept }
            let fits = at.contains { isBlank(String(decoding: all[..<$0], as: UTF8.self)[...]) && isBlank(String(decoding: all[($0 + kept.count)...], as: UTF8.self)[...]) }
            let first = tidy.prefix { !$0.isNewline }, isLong = tidy.contains(where: \.isNewline)
            expect(fits && !isBlank(tidy.suffix(1)) && !isBlank(first), "\(text.debugDescription) became \(tidy.debugDescription)")
            if isLong, let from = at.first(where: { isBlank(String(decoding: all[..<$0], as: UTF8.self)[...]) }), from > 0 { expect(all[from - 1] == 10, "\(text.debugDescription): the first line lost its indentation") }
            if !isLong { expect(!isBlank(tidy.prefix(1)), "\(text.debugDescription) keeps the space before it") }
            expect(tidy.tidy.isExactly(tidy), "\(text.debugDescription) changes when it is saved again")
            let there = try Place.store.read(key("E"))
            try Place.store.put(text, on: key("E"), over: there)
            expect(try Place.store.read(key("E"))?.isExactly(tidy) == true && Disk.it["/t/keys/E.txt"]?.bytes == kept, "\(text.debugDescription) came back as something else")
        }
    }

    test("a text of 1 MB is kept, one byte more is refused") {
        fresh()
        let big = String(repeating: "é", count: 500_000)
        try Place.store.put(big, on: key("A"), over: nil)
        expect(try Place.store.read(key("A")) == big, "it came back as something else")
        expect(error("put", "A", big + "x") == "long" && file("A") == big, "a longer one isn’t refused")
        expect(error("put", "A", " \n") == "empty" && file("A") == big, "nothing but space isn’t refused")
    }

    test("a link and a long text are shown short") {
        for (text, plain) in [("https://www.example.com/a", "example.com/a"), ("http://example.com", "example.com"), ("https://", "https://"), ("see https://a.b", "see https://a.b")] { expect(text.plain == plain, "\(text) shows as \(text.plain)") }
        expect(String(repeating: "a", count: 99).brief(60) == String(repeating: "a", count: 60) + "…", "a long word isn’t cut")
        expect("one\n\n two\tthree".brief(60) == "one two three" && "one".brief(3) == "one", "lines aren’t joined")
    }

    test("the letters are the ones printed on the keyboard") {
        for (name, layout, want) in [("American", Keyboard.american, ["Q": "Q", "1": "1", "B": "B"]), ("French", Keyboard.french, ["Q": "A", "W": "Z", "A": "Q", "Z": "W", "1": "1", "5": "5"]), ("German", Keyboard.german, ["Z": "Y", "Q": "Q"]),
                                     ("Dvorak", Keyboard.dvorak, ["Q": "'", "W": ",", "S": "O"]), ("Turkish", Keyboard.turkish, ["R": "I", "S": "İ"])] {
            fresh(["Q": "one"])
            Keyboard.layout = layout
            let letters = said("state")["letters"] as? [String: String] ?? [:]
            for (place, letter) in want { expect(letters[place] == letter, "\(name): the key at \(place) shows \(letters[place] ?? "nothing")") }
            expect(Set(letters.values).count == 20, "\(name): two keys show the same letter: \(letters)")
            let tuck = Tuck()
            tuck.open(byShortcut: true, copied: nil); tuck.edit(key("Q")); tuck.type("two"); tuck.save()
            expect(tuck.note.text == "Saved on \(want["Q"] ?? "Q").", "\(name): it says \(tuck.note.text)")
        }
    }

    test("a shortcut has a name, says what it would type, and needs ⌘, ⌥ or ⌃") {
        fresh()
        for (name, shows, types) in [("alt+t", "⌥T", "†"), ("ctrl+alt+shift+cmd+f14", "⌃⌥⇧⌘F14", ""), ("f5", "F5", ""), ("shift+f20", "⇧F20", ""), ("cmd+space", "⌘Space", ""), ("alt+left", "⌥←", "ø"), ("alt+e", "⌥E", ""), ("cmd+l", "⌘L", "")] {
            let settings = said("settings", "shortcut", name)["settings"] as? [String: Any]
            expect(settings?["shortcut"] as? String == shows && settings?["types"] as? String == (name == "alt+left" ? "" : types), "\(name) is \(settings ?? [:])")
        }
        for name in ["shift+g", "a", "nope", "alt+", "", "hyper+a", "f21"] { expect(error("settings", "shortcut", name) == "usage", "“\(name)” is taken as a shortcut") }
        Shortcut.taken = [Shortcut(code: 0, held: Shortcut.option)]
        expect(error("settings", "shortcut", "alt+a") == "taken" && Settings.now.shortcut == Shortcut(code: 37, held: Shortcut.command), "one of another app is taken")
        for key in Key.all { expect(Commands.keys(key.name.lowercased())?.code == key.code && Commands.keys("shift+" + key.name)?.held == Shortcut.shift, "\(key.name) can’t be named") }
    }

    test("every command does what it says, and says what it did") {
        fresh(["Q": "one", "W": "two"])
        expect((said("state")["keys"] as? [String: String]) == ["Q": "one", "W": "two"] && said("state")["running"] as? Bool == false, "state")
        expect(said("read", "q")["text"] as? String == "one", "read")
        expect(said("copy", "W")["ok"] as? Bool == true && Clipboard.text == "two" && Clipboard.isPrivate, "copy")
        Place.typed = Data("from\nthe input\n".utf8)
        _ = said("put", "Z", "-"); _ = said("put", "G", "a \"text\"\\"); _ = said("move", "G", "Q"); _ = said("delete", "W")
        expect(file("Z") == "from\nthe input" && file("Q") == "a \"text\"\\" && file("G") == "one" && file("W") == nil, "put, move and delete")
        expect(said("read", "Q")["text"] as? String == "a \"text\"\\", "a text with quotes comes out as another")
        _ = said("undo")
        expect(said("undo")["keys"] as? [String] == ["G", "Q"] && file("Q") == "one" && file("W") == "two", "undo")
        _ = said("redo")
        expect(file("G") == "one", "redo")
        for (words, code) in [(["read", "P"], "key"), (["read"], "key"), (["read", "B"], "empty"), (["copy", "B"], "empty"), (["delete", "B"], "empty"), (["put", "Q"], "usage"), (["window"], "closed"), (["press", "q"], "closed"), (["dance"], "usage"),
                              (["settings", "pocket", "true"], "usage"), (["settings", "login", "yes"], "usage"), (["settings", "colour", "on"], "usage"), (["settings", "pocket"], "usage")] {
            let answer = Commands.said(words)
            expect(answer.hasPrefix("{\"ok\":false") && answer.contains("\"error\":\"\(code)\""), "\(words) says \(answer)")
        }
        Place.typed = Data([0x63, 0xe9])
        expect(error("put", "B", "-") == "unreadable" && file("B") == nil, "bytes that aren’t text are saved")
        for _ in 0..<9 { _ = said("undo") }
        expect(error("undo") == "nothing", "undo at the end")
        expect((said("settings", "pocket", "on")["settings"] as? [String: Any])?["pocket"] as? Bool == true && Settings.now.pocket && Door.asked.last == ["window"] && Door.asked.contains(["reload"]), "settings")
        expect((said("settings", "login", "on")["settings"] as? [String: Any])?["login"] as? Bool == true, "login")
        expect(Commands.said(["help"]).contains("tuck state"), "help")
        fresh(old: ["old one", "old two"])
        expect(said("read", "2")["text"] as? String == "old two", "before the first start the old texts aren’t there")
        _ = said("delete", "2")
        expect(said("state")["missing"] as? Int == 1 && said("import")["brought"] as? Int == 1 && file("2") == "old two", "import")
        fresh()
        Disk.it["/old"] = Contents.Node(bytes: Array("{".utf8))
        expect(error("put", "Q", "x") == "old" && !Disk.exists("/t/keys") && said("state")["error"] as? String == "old", "it writes although the old texts can’t be read")
        expect(said("start-empty")["ok"] as? Bool == true && error("put", "Q", "x") == nil && file("Q") == "x", "start-empty")
        Disk.it["/t/keys/Q.txt"] = Contents.Node(bytes: [0xff])
        expect(((said("state")["keys"] as? [String: Any])?["Q"] as? [String: String]) == ["unreadable": "/t/keys/Q.txt"] && error("put", "Q", "y") == "unreadable" && Disk.it["/t/keys/Q.txt"]?.bytes == [0xff], "a file that isn’t text")
    }

    test("a command says whether Tuck isn’t running or didn’t answer") {
        fresh()
        expect(error("open") == "closed", "nothing runs: \(Commands.said(["open"]))")
        Door.reply = .silent
        expect(error("press", "cmd+a") == "silent" && Commands.said(["open"]).contains("look before you ask again"), "no answer: \(Commands.said(["open"]))")
        expect(said("state")["running"] as? Bool == true, "one that is too busy to answer counts as not running")
        Door.reply = .said("{\"ok\":true,\"open\":true}")
        expect(said("open")["open"] as? Bool == true, "the answer isn’t passed on")
        _ = said("screenshot", "a.png"); _ = said("screenshot", "/b.png")
        expect(Door.asked.suffix(2) == [["screenshot", "/here/a.png"], ["screenshot", "/b.png"]], "the picture goes to \(Door.asked.suffix(2))")
    }

    test("the made-up disk does what a real one does") {
        let folder = NSTemporaryDirectory() + "tuck-disk-\(getpid())"
        try FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(atPath: folder) }
        var disk = Contents(), dice = Dice(seed: UInt64(number("SEED") ?? 1))
        for part in folder.split(separator: "/").indices.map({ "/" + folder.split(separator: "/")[...$0].joined(separator: "/") }) { disk[part] = Contents.Node(isFolder: true) }
        Disk.use(disk)
        let names = ["a", "b", "f", "f/a", "f/b", "a/x", "none/x"].map { folder + "/" + $0 }
        var open: [(Int32, Int32)] = [], way: [String] = []
        func same(_ what: String, _ real: () -> Int, _ madeUp: () -> Int) {
            way.append(what)
            errno = 0; let one = real(), why = errno
            errno = 0; let two = madeUp(), whyToo = errno
            expect(one == two && (one >= 0 || why == whyToo), "\(way.suffix(8).joined(separator: ", ")): macOS says \(one) (\(why)), the made-up disk \(two) (\(whyToo))")
        }
        for _ in 0..<1500 {
            let one = names[dice.upTo(names.count)], two = names[dice.upTo(names.count)], short = String(one.dropFirst(folder.count + 1))
            switch dice.upTo(9) {
            case 0, 1:
                let how = [O_RDONLY, O_WRONLY | O_CREAT | O_EXCL, O_RDWR | O_CREAT][dice.upTo(3)]
                var files: (Int32, Int32) = (-1, -1)
                same("open \(short) \(how)", { files.0 = MacDisk.open(one, how); return files.0 < 0 ? -1 : 0 }, { files.1 = Disk.open(one, how); return files.1 < 0 ? -1 : 0 })
                if files.0 >= 0, files.1 >= 0 {
                    if how != O_RDONLY { let bytes = Array("\(way.count)".utf8); same("write", { bytes.withUnsafeBytes { MacDisk.write(files.0, $0) } }, { bytes.withUnsafeBytes { Disk.write(files.1, $0) } }) }
                    open.append(files)
                }
            case 2: let how = [0, RENAME_EXCL, RENAME_SWAP][dice.upTo(3)]; if !two.hasPrefix(one + "/"), !one.hasPrefix(two + "/") { same("rename \(short) to \(two.dropFirst(folder.count + 1)) \(how)", { Int(MacDisk.rename(one, two, how)) }, { Int(Disk.rename(one, two, how)) }) }
            case 3: same("unlink \(short)", { Int(MacDisk.unlink(one)) }, { Int(Disk.unlink(one)) })
            case 4: same("folder \(short)", { Int(MacDisk.makeFolder(one)) }, { Int(Disk.makeFolder(one)) })
            case 5: same("exists \(short)", { MacDisk.exists(one) ? 1 : 0 }, { Disk.exists(one) ? 1 : 0 })
            case 6: same("list \(short)", { MacDisk.list(one).map { $0.joined().hash } ?? -1 }, { Disk.list(one).map { $0.joined().hash } ?? -1 })
            case 7 where !open.isEmpty:
                let (real, madeUp) = open[dice.upTo(open.count)]
                same("size", { MacDisk.size(real) ?? -2 }, { Disk.size(madeUp) ?? -2 })
                same("lock", { MacDisk.lock(real) ? 1 : 0 }, { Disk.lock(madeUp) ? 1 : 0 })
                var bytes = [UInt8](repeating: 0, count: 3), others = bytes
                same("read", { bytes.withUnsafeMutableBytes { MacDisk.read(real, $0) } }, { others.withUnsafeMutableBytes { Disk.read(madeUp, $0) } })
                expect(bytes == others, "\(way.suffix(8)): it reads \(others), not \(bytes)")
            default: if !open.isEmpty { let (real, madeUp) = open.remove(at: dice.upTo(open.count)); same("close", { Int(MacDisk.close(real)) }, { Int(Disk.close(madeUp)) }) }
            }
        }
        for (real, _) in open { MacDisk.close(real) }
        note("\(way.count) calls")
    }
}
