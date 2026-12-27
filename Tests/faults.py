#!/usr/bin/env python3
"""Proves the tests: plants faults in a copy of Tuck and shows which test finds each. All are built in at once, and FAULT=number switches one on.

  faults.py build                     the copy, its test program and its app, in build/made/faults
  faults.py run [NUMBER…]             the core's tests against each, and the app's for those that the core can't see
  faults.py list
"""
import json, os, re, shutil, subprocess, sys, time

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
AT = REPO + "/build/made/faults"
# What a person would notice, the file, and what stands there → what stands there instead. FAULT is true while this one is switched on.
FAULTS = [
    ("Two copies at once: no lock", "Core/Store", "!Disk.lock(lock)", "!(FAULT || Disk.lock(lock))"),
    ("A text that changed meanwhile is written over", "Core/Store", "guard try holds(change.before, on: change.keys) else { throw changed(change.keys) }\n            try Files.makeFolder", "guard try FAULT || holds(change.before, on: change.keys) else { throw changed(change.keys) }\n            try Files.makeFolder"),
    ("A text is written in place", "Core/Store", "            try Files.write(text, to: temporary)\n            done = Disk.rename(temporary, paths[0], change.before[0] == nil ? RENAME_EXCL : 0)",
     "            if FAULT { Disk.unlink(paths[0]); try Files.write(text, to: paths[0]); done = 0 } else {\n            try Files.write(text, to: temporary)\n            done = Disk.rename(temporary, paths[0], change.before[0] == nil ? RENAME_EXCL : 0) }"),
    ("A text isn’t on the disk before it is renamed", "Core/Files", "guard Disk.flush(file, F_BARRIERFSYNC) == 0", "guard FAULT || Disk.flush(file, F_BARRIERFSYNC) == 0"),
    ("Two keys trade in two steps", "Core/Store", "default: Disk.rename(paths[0], paths[1], RENAME_SWAP)", "default: FAULT ? { () -> Int32 in for (path, text) in zip(paths, change.after) { Disk.unlink(path); try? Files.write(text!, to: path) }; return 0 }() : Disk.rename(paths[0], paths[1], RENAME_SWAP)"),
    ("The change comes before its record", "Core/Store", "            try Files.write(String(decoding: Self.writer", "            if FAULT { try perform(change) }\n            try Files.write(String(decoding: Self.writer", "            do { try perform(change) } catch { Disk.unlink(", "            do { if !FAULT { try perform(change) } } catch { Disk.unlink("),
    ("“Saved” is said before the folder is on the disk", "Core/Store", "            throw trouble\n        }\n        Files.settle(keys)", "            throw trouble\n        }\n        if !FAULT { Files.settle(keys) }"),
    ("The first texts are filled in where everybody looks", "Core/Store", 'filling = home + "/keys-new"', 'filling = FAULT ? keys : home + "/keys-new"'),
    ("Undo doesn’t mark that it is going on", "Core/Store", "guard let going = mark(name, .now) else", "guard let going = FAULT ? name : mark(name, .now) else"),
    ("What was undone is forgotten before the new change is made", "Core/Store", "            let last = try tidyRecords().last\n", "            let last = try tidyRecords().last\n            if FAULT { for name in try names() where name.hasSuffix(Mark.undone.rawValue) { Disk.unlink(\"\\(records)/\\(name)\") } }\n"),
    ("A change that was cut off counts as done", "Core/Store", "happened = try !holds(record.before", "happened = try FAULT || !holds(record.before"),
    ("Undo only for an hour", "Core/Store", "changed < Disk.now - 86_400", "changed < Disk.now - (FAULT ? 3_600 : 86_400)"),
    ("A key that can’t be read now looks empty", "Core/Store", "        catch let trouble as Trouble { throw Trouble(code: trouble.code, say: trouble.code == \"unreadable\"", "        catch let trouble as Trouble { if FAULT, trouble.code != \"unreadable\" { return nil }; throw Trouble(code: trouble.code, say: trouble.code == \"unreadable\""),
    ("The old Tuck’s broken file counts as empty", "Core/Store", "jsonObject(with: Data(text.utf8)) as? [Any] else { throw trouble }", "jsonObject(with: Data(text.utf8)) as? [Any] else { if FAULT { return [] }; throw trouble }"),
    ("The old texts arrive in another order", "Core/Store", "for entry in entries {", "for entry in FAULT ? entries.reversed() : entries {"),
    ("1 MB is counted in letters", "Core/Store", "guard text.utf8.count <= Self.longest", "guard (FAULT ? text.count : text.utf8.count) <= Self.longest"),
    ("Two texts that only look the same count as one", "Core/Text", "{ utf8.elementsEqual(other.utf8) }", "{ FAULT ? self == other : utf8.elementsEqual(other.utf8) }"),
    ("The first line loses its indentation", "Core/Text", "guard first != startIndex,", "guard !FAULT, first != startIndex,"),
    ("A text that was written in part counts as saved", "Core/Files", "rest = rest.dropFirst(wrote)", "rest = rest.dropFirst(FAULT ? rest.count : wrote)"),
    ("A file that isn’t text looks like an empty key", "Core/Tuck", "?? .empty } catch { return .unreadable }", "?? .empty } catch { return FAULT ? .empty : .unreadable }"),
    ("Closing the panel throws unsaved words away", "Core/Tuck", "if !isUnfinished { screen = .keys }", "if FAULT || !isUnfinished { screen = .keys }"),
    ("A text can be on two keys", "Core/Tuck", "where: { $0 != key && held", "where: { !FAULT && $0 != key && held"),
    ("After Delete there is no Undo", "Core/Tuck", "(text: \"Deleted “\\(over.brief(60))”.\", canUndo: true)", "(text: \"Deleted “\\(over.brief(60))”.\", canUndo: !FAULT)"),
    ("Saving asks nobody when the key changed", "Core/Tuck", "try store.put(draft, on: key, over: over)", "try store.put(draft, on: key, over: FAULT ? store.read(key) : over)"),
    ("What is on a key already is offered again", "Core/Tuck", "!held.contains(.text(text)) { draft = text }", "FAULT || !held.contains(.text(text)) { draft = text }"),
    ("Shortcuts of other apps are taken", "Core/Tuck", "guard !isTaken(new) else", "guard FAULT || !isTaken(new) else"),
    ("Esc while choosing a shortcut leaves none", "Core/Tuck", "if isRecording != oldValue {", "if isRecording != oldValue, !FAULT || isRecording {"),
    ("Settings aren’t kept", "Core/Tuck", "try new.save(); settings = new", "if !FAULT { try new.save() }; settings = new"),
    ("Closed while it waits for keys, it takes the next ones", "Core/Tuck", "func closed() { isRecording = false }", "func closed() { if !FAULT { isRecording = false } }"),
    ("⌘, throws unsaved words away", "Core/Tuck", "guard !isUnfinished else { note = Note(text: \"Save", "guard FAULT || !isUnfinished else { note = Note(text: \"Save"),
    ("A key copies what it held when the panel opened", "Core/Tuck", "            guard let text = try store.read(key) else { return look() }", "            guard let text = try FAULT ? { () -> String? in if case .text(let text) = held[key.index] { return text }; return nil }() : store.read(key) else { return look() }"),
    ("Finder shows another file than the broken one", "Core/Tuck", "let path = screen == .unreadable ?", "let path = !FAULT && screen == .unreadable ?"),
    ("A single letter can become the shortcut", "Core/Shortcut", "(held & ~Self.shift != 0 ||", "(FAULT || held & ~Self.shift != 0 ||"),
    ("A French keyboard shows & for 1", "Core/Shortcut", "|| shifted.first?.isNumber == true", "|| !FAULT && shifted.first?.isNumber == true"),
    ("F13 is called F12", "Core/Shortcut", "return \"F\\(number + 1)\"", "return \"F\\(number + (FAULT ? 0 : 1))\""),
    ("Settings don’t say what ⌥T would type", "Core/Shortcut", "guard held & (Self.command | Self.control) == 0, let text", "guard !FAULT, held & (Self.command | Self.control) == 0, let text"),
    ("A command that failed ends as if it had worked", "Core/Commands", "? 1 : 0", "? FAULT ? 0 : 1 : 0"),
    ("Bytes that aren’t text are changed and saved", "Core/Commands", "String(validating: Place.input(), as: UTF8.self) :", "(FAULT ? String(decoding: Place.input(), as: UTF8.self) : String(validating: Place.input(), as: UTF8.self)) :"),
    ("A shortcut set by a command works only after a new start", "Core/Commands", "_ = Door.ask([\"reload\"])", "if !FAULT { _ = Door.ask([\"reload\"]) }"),
    ("Others on this Mac can read the texts", "App/MacDisk", "how | O_CLOEXEC, 0o600)", "how | O_CLOEXEC, FAULT ? 0o644 : 0o600)"),
    ("Others on this Mac can give commands", "App/Door", "chmod(Place.home + \"/door\", 0o600)", "chmod(Place.home + \"/door\", FAULT ? 0o666 : 0o600)"),
    ("A busy Tuck is reported as not running", "App/Door", "?? .silent", "?? (FAULT ? .closed : .silent)"),
    ("Two Tucks can run beside each other", "App/Door", "guard hold(true) else", "guard FAULT || hold(true) else"),
    ("On a full disk Tuck doesn’t start", "App/Door", "{ lock < 0 || flock", "{ !FAULT && lock < 0 || flock"),
    ("Starting Tuck again shows nothing", "App/App", "            _ = Door.ask([\"open\"])\n", "            if !FAULT { _ = Door.ask([\"open\"]) }\n"),
    ("Clipboard managers keep what Tuck copies", "App/Mac", "PasteboardPutItemFlavor(board, item, \"org.nspasteboard", "FAULT || PasteboardPutItemFlavor(board, item, \"org.nspasteboard"),
    ("A password from the clipboard is offered", "App/Mac", "var isPrivate: Bool { board", "var isPrivate: Bool { !FAULT && board"),
    ("The panel stays after a key copied", "App/App", "in leave(after: 0.14) }", "in if !FAULT { leave(after: 0.14) } }"),
    ("For a moment after closing, Tuck still takes the keys", "App/App", "        watch(false)\n        Hotkeys.release()", "        watch(false)\n        if !FAULT { Hotkeys.release() }"),
    ("A key right after the shortcut goes to the app in front", "App/App", "Hotkeys.catch(after:", "if !FAULT { Hotkeys.catch(after:", " ?? .usual); wish(.toggle)", " ?? .usual) }; wish(.toggle)"),
    ("Tuck starts itself over with unsaved words", "App/App", "guard !isVisible, !tuck.isUnfinished else", "guard !isVisible, FAULT || !tuck.isUnfinished else"),
    ("Starting itself over, Tuck keeps its lock", "App/App", "        Door.hold(false) //", "        if !FAULT { Door.hold(false) } //"),
    ("Tuck stays large after closing", "App/App", "            App.over([\"-rest\"])", "            if !FAULT { App.over([\"-rest\"]) }"),
    ("Freed memory stays with Tuck", "App/App", "if getenv(\"MallocSpaceEfficient\") == nil {", "if !FAULT, getenv(\"MallocSpaceEfficient\") == nil {"),
    ("What another program writes into a file isn’t seen", "App/App", "+ Key.all.map(Place.store.path) : [])", "+ (FAULT ? [] : Key.all.map(Place.store.path)) : [])"),
    ("⌘Z in the text box changes the keys", "App/App", "case (\"z\", let editor?): editor.takeBack(redo: shift)", "case (\"z\", let editor?): FAULT ? tuck.undo(redo: shift) : editor.takeBack(redo: shift)"),
    ("⌘X and ⌘C in the text box leave out the private mark", "App/Board", "        if selectedRange().length > 0 { try? Clipboard", "        if FAULT { Copied.board.clearContents(); Copied.board.setString((string as NSString).substring(with: selectedRange()), forType: .string) } else if selectedRange().length > 0 { try? Clipboard"),
    ("What ⌘Z brings back isn’t saved", "App/Board", "        didChangeText()\n", "        if !FAULT { didChangeText() }\n"),
    ("Letting go on another key presses that one", "App/Board", "else if let target, target.spot == was {", "else if let target, FAULT || target.spot == was {"),
    ("A right click does nothing", "App/Board", "rightMouseDown(with event: NSEvent) {\n        if tuck", "rightMouseDown(with event: NSEvent) {\n        if !FAULT, tuck"),
    ("↓ goes to the wrong key", "App/Board", "case 125: step(5)", "case 125: step(FAULT ? 4 : 5)"),
    ("Tab in the text box types a tab", "App/Board", "case #selector(NSResponder.insertTab(_:)): walk(1)", "case #selector(NSResponder.insertTab(_:)) where !FAULT: walk(1)"),
    ("⇧Return saves", "App/Board", "App.isShift ? text.insertNewline", "App.isShift && !FAULT ? text.insertNewline"),
    ("What was copied elsewhere is offered but not selected", "App/Board", "NSRange(location: 0, length: draft.length)", "NSRange(location: 0, length: FAULT ? 0 : draft.length)"),
    ("The pencils have no name for VoiceOver", "App/Board", "default: setAccessibilityRole(.button); setAccessibilityLabel(part.name)", "default: setAccessibilityRole(.button); setAccessibilityLabel(FAULT && part.name.hasPrefix(\"Change \") ? \"\" : part.name)"),
    ("VoiceOver doesn’t hear whether a switch is on", "App/Board", "setAccessibilityValue(isOn ? 1 : 0)", "setAccessibilityValue(isOn && !FAULT ? 1 : 0)"),
    ("In the dark, the panel is light", "App/Board", "== .darkAqua ? .dark : .light }", "== .darkAqua && !FAULT ? .dark : .light }"),
    ("The key that copies doesn’t light up", "App/Board", "let isLit = tuck.copied == key ||", "let isLit = !FAULT && tuck.copied == key ||"),
    ("The keys show no text", "App/Board", "write(line.plain.prefix(160)", "write(line.plain.prefix(FAULT ? 0 : 160)"),
    ("A switch that is on is drawn as off", "App/Board", "round(frame, 12, isOn ? paint.go : paint.off)", "round(frame, 12, isOn != FAULT ? paint.go : paint.off)"),
    ("Nobody sees where the arrows are", "App/Board", "if isFocus { ring(frame", "if isFocus, !FAULT { ring(frame"),
    ("Dragging trades with the key next to it", "App/Board", "if let seen = text(from), let to = Key.all.first(where: { frame($0).contains(now) })", "if let seen = text(from), let to = Key.all.first(where: { frame($0).contains(FAULT ? NSPoint(x: now.x + 114, y: now.y) : now) })"),
    ("Another shortcut works only after a new start", "App/Keyboard", "        if let opener { UnregisterEventHotKey(opener) }\n", "        if FAULT, opener != nil { return }\n        if let opener { UnregisterEventHotKey(opener) }\n"),
]
IN_CORE = lambda fault: fault[1].startswith("Core/") or fault[1] == "App/MacDisk"
HARMFUL = "A single letter can become the shortcut"  # For the whole Mac, so this one never runs in an app.


def sh(*words, **more):
    return subprocess.run(words, capture_output=True, text=True, **more)


def plant():
    shutil.rmtree(AT + "/Sources", ignore_errors=True)
    shutil.copytree(REPO + "/Sources", AT + "/Sources")
    for number, (what, file, *changes) in enumerate(FAULTS, 1):
        path = f"{AT}/Sources/{file}.swift"
        text = open(path).read()
        for old, new in zip(changes[::2], changes[1::2]):
            if text.count(old) != 1:
                raise SystemExit(f"{number} {what}: “{old}” is there {text.count(old)} times")
            text = text.replace(old, new.replace("FAULT", f"fault({number})"))
        open(path, "w").write(text)
    open(AT + "/Sources/Core/Fault.swift", "w").write("import Darwin\nprivate let planted = getenv(\"FAULT\").map { atoi($0) } ?? 0\nfunc fault(_ number: Int32) -> Bool { planted == number }\n")


def build():
    plant()
    for name in ("Tests", "scripts", "assets"):
        shutil.copytree(f"{REPO}/{name}", f"{AT}/{name}", dirs_exist_ok=True)
    # The compiler's cache takes 300 MB: one is enough for both, always by the same path, or its parts don't fit together.
    cache = REPO + "/build/made/cache"
    os.makedirs(AT + "/build/made", exist_ok=True)
    core = sh("zsh", "-c", "swiftc -Onone -swift-version 5 -module-cache-path $CACHE Sources/Core/*.swift Sources/App/MacDisk.swift Tests/Core/*.swift -o build/made/tests", cwd=AT, env={**os.environ, "CACHE": cache})
    app = sh("scripts/build.sh", cwd=AT, env={**os.environ, "CACHE": cache})
    for said in (core, app):
        if said.returncode:
            raise SystemExit("\n".join(line for line in (said.stdout + said.stderr).splitlines() if "error" in line))


def tried(number):
    """Which test finds it, and in how many seconds."""
    fault, env = FAULTS[number - 1] if number else ("nothing", "Core/"), {**os.environ, "FAULT": str(number)}
    began = time.time()
    if IN_CORE(fault):
        said = sh(AT + "/build/made/tests", env=env, timeout=120)
        if said.returncode or not number:
            return said.returncode, "core", first(said.stdout) or "it crashed", time.time() - began
        if fault[0] == HARMFUL:
            return 0, "", "", time.time() - began
    said = sh(sys.executable, REPO + "/Tests/App/run.py", "--first", "--app", AT + "/build/Tuck 2.app", "--seen", AT + "/seen", env=env, timeout=300)
    return said.returncode == 1, "app", first(said.stdout), time.time() - began  # 3 says that the screen is locked, which finds nothing.


WHY = False


def first(said):
    found = re.search(r"^NO  (.*?) \(\d+ ms\)(?!: not now)(.*)", said, re.M)
    return found[1] + (found[2][:300] if WHY else "") if found else ""


def main():
    global WHY
    WHY = "--why" in sys.argv
    words = [w for w in sys.argv[1:] if w != "--why"] or ["list"]
    if words[0] == "list":
        for number, fault in enumerate(FAULTS, 1):
            print(f"{number:3} {fault[0]}")
    elif words[0] == "build":
        began = time.time()
        build()
        print(f"{len(FAULTS)} faults planted and built in {time.time() - began:.0f} s")
    else:
        if not os.path.exists(AT + "/build/Tuck 2.app/Contents/MacOS/tuck"):
            raise SystemExit("Nothing is built, and a test that can't start finds nothing. First: Tests/faults.py build")
        missed, path = [], AT + "/found.json"
        found = json.load(open(path)) if os.path.exists(path) else {}
        for number in map(int, words[1:]) if words[1:] else range(1, len(FAULTS) + 1):
            code, where, name, took = tried(number)
            what = FAULTS[number - 1][0] if number else "nothing"
            if number and not WHY:
                found[what] = [where, name] if code else ["", ""]
                json.dump(found, open(path, "w"), indent=1, ensure_ascii=False)
            if not code and number:
                missed.append(number)
            print(f"{number:3} {'found ' if code else 'MISSED'} {took:5.1f} s  {what}{f' → {where}: {name}' if code else ''}", flush=True)
        return 1 if missed else 0


if __name__ == "__main__":
    sys.exit(main())
