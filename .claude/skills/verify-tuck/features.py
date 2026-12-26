"""One function for each feature that a person can reach. Each is described in features/<name>.md."""
import json, os, re, subprocess, time
from drive import Copy, SHORTCUT, sh

TEXTS = ["me@example.com", "https://www.example.com/meet/sam-and-robin", "Hi Sam,\n\nThanks for your message. I will look at it tomorrow and write back.\n\nRobin", "+31 6 12345678",
         "12 Canal Street\n1011 AB Amsterdam", "NL00 BANK 0123 4567 89", "https://github.com/example/project/issues/new", "git log --oneline --graph --all", "שלום, תודה על ההודעה",
         "👩‍👩‍👧‍👦 see you there 🎉", "VAT NL001234567B01", "Best wishes,\nRobin", "ssh robin@server.example.com", "Please find the invoice attached. The payment term is 30 days."]
KEYS = "12345QWERTASDFGZXCVB"
ALL = {}


def feature(work=None, screen=False):
    def add(work):
        ALL[work.__name__.replace("_", "-")] = (work, screen)
        return work
    return add(work) if work else add


def drawn(copy):
    """A panel has its picture, so nobody has to believe the names alone."""
    return os.path.getsize(f"{copy.dir}/{[f for f in os.listdir(copy.dir) if f.endswith('.png')][-1]}") > 5000


@feature
def copy_a_text(b, me):
    """One key, and the text is on the clipboard and the panel is gone."""
    c = Copy(b, me, old=TEXTS).start()
    c("open"); c("close"); c("open")
    c.picture("open")
    said = c("press", "q")
    c.check("the key lit up", said["copied"] == "Q")
    c.picture("copied")
    c.check("the whole text is on the clipboard", c.clipboard()["text"] == TEXTS[5])
    c.check("marked so that clipboard managers don’t keep it", "org.nspasteboard.ConcealedType" in c.clipboard()["types"])
    c.until("the panel closed by itself", lambda: not c.window()["open"], 1)
    c("open"); c("click", "3")
    c.check("a click does the same, with every line", c.clipboard()["text"] == TEXTS[2])
    c.until("and closes", lambda: not c.window()["open"], 1)
    c("copy", "1")
    c.check("so does the command line", c.clipboard()["text"] == TEXTS[0])
    c("open"); c("press", "alt+e")
    c.check("⌥ may still be held", c.clipboard()["text"] == TEXTS[7])


@feature
def open_and_close(b, me):
    """The shortcut opens the panel and closes it again."""
    if b.locked():
        return "skipped"
    with b.keys:
        c = Copy(b, me, old=TEXTS).start(keys=True)
        c.check("it waits without a window", c.window().get("waiting") is True)
        for press in range(10):
            want = press % 2 == 0
            c.post(done=lambda: c.window()["open"] == want)  # A second press would undo the first.
            c.until(f"press {press + 1} {'opened' if want else 'closed'} it", lambda: c.window()["open"] == want and c.seen() == want, 3)
        c("open"); c("press", "esc")
        c.check("Esc closes it", not c.window()["open"])
        c("open"); c("press", "cmd+w")
        c.check("⌘W closes it", not c.window()["open"])
        c("open"); c("press", "shift+q"); c("press", "esc")
        c.check("Esc in a text goes back to the keys", c.window()["screen"] == "keys" and c.window()["open"])
        c.end()


@feature
def quick_hand(b, me):
    """⌥T and a key pressed so fast that there is no window yet."""
    if b.locked():
        return "skipped"
    with b.keys:
        # The shortcut's own keys stay held, so that a press that Tuck misses types nothing in the app in front.
        c, came = Copy(b, me, old=TEXTS), []
        c("state"); c("settings", "shortcut", "ctrl+alt+shift+cmd+f14")
        for gap in (40, 70, 100, 150, 250) * 2:
            c.start("-rest")
            c.clipboard("nothing yet")
            time.sleep(.4)
            for _ in range(8):
                if b.tool("quick", gap, 21) == "1":
                    break
                c.note("macOS passed this shortcut to nobody, so it is sent again")
            end = time.time() + 1
            while c.clipboard().get("text") != TEXTS[3] and time.time() < end:
                time.sleep(.03)
            came.append((gap, c.clipboard().get("text") == TEXTS[3]))
            if came[-1][1]:
                c.until("the panel went away by itself", lambda: not c.window()["open"], 2)
            c.end()
        c.check(f"at least 9 of 10 quick keys copy, by ms after the shortcut: {came}", sum(fine for _, fine in came) >= 9)


@feature
def put_a_text(b, me):
    """An empty key takes a new text."""
    c = Copy(b, me).start()
    c("open")
    c.picture("empty")
    c.check("an empty Tuck says what to do", c.has("Press a key to put a text on it"))
    c("point", "W"); c("press", "right"); c.picture("empty-pointed"); c("press", "esc"); c("open")
    said = c("press", "g")
    c.check("an empty key opens the text box", said["screen"] == "editing" and c.has("G: New text"))
    c("type", "first line"); c("press", "shift+return"); c("type", "second line “quoted” -- as typed")
    c.picture("typing")
    c("press", "return")
    c.check("Return saves it, ⇧Return is a new line", c.file("G") == "first line\nsecond line “quoted” -- as typed")
    c.picture("saved")
    c.check("it says so", c.has("Saved on G."))
    c("click", "B"); c("type", "with the button"); c("click", "Save")
    c.check("Save does the same", c.file("B") == "with the button")
    c.clipboard("pasted\nin two lines")
    c("press", "v"); c("press", "cmd+a"); c("press", "cmd+v"); c("press", "return")
    c.check("⌘V pastes", c.file("V") == "pasted\nin two lines")
    c("press", "z"); c("press", "cmd+a"); c("type", " "); c("press", "return")
    c.check("nothing but a space isn’t saved", c.file("Z") is None and c.window()["screen"] == "editing")
    c("click", "Cancel")
    c.check("Cancel leaves the key empty", c.file("Z") is None and c.window()["screen"] == "keys")


@feature
def change_a_text(b, me):
    """⇧ and the key, the pencil, or a right click change a text."""
    c = Copy(b, me, old=TEXTS).start()
    c("open")
    c("hold", "shift"); c.picture("holding-shift"); c("hold", "nothing")
    said = c("press", "shift+q")
    c.check("⇧Q opens Q’s text", said["draft"] == TEXTS[5] and c.has("Q: Changing"))
    c.picture("changing")
    c("press", "cmd+a"); c("type", "NL99 NEW"); c("press", "return")
    c.check("the file has the new text", c.file("Q") == "NL99 NEW")
    c("click", "Undo")
    c.check("Undo brings the old one back", c.file("Q") == TEXTS[5])
    c("point", "W"); c.picture("pencil")
    c.check("the pencil opens it too", c("click", "Change W")["draft"] == TEXTS[6])
    c("press", "cmd+a"); c("press", "cmd+x")
    c.check("⌘X cuts", c.window()["draft"] == "" and c.clipboard()["text"] == TEXTS[6])
    c.check("marked like every text that Tuck copies", "org.nspasteboard.ConcealedType" in c.clipboard()["types"])
    c("press", "cmd+z")
    c.check("⌘Z in the text box brings the words back", c.window()["draft"] == TEXTS[6])
    c("press", "cmd+shift+z")
    c.check("⇧⌘Z takes them away again", c.window()["draft"] == "")
    c("press", "esc")
    c.check("Esc keeps the old text", c.file("W") == TEXTS[6])
    c("open"); c("press", "shift+e"); c("type", " --unfinished"); c("close"); c("open")
    c.check("words that aren’t saved are still there after closing", c.window()["draft"] == TEXTS[7] + " --unfinished")


    c("press", "cmd+comma")
    c.check("⌘, doesn’t throw them away", c.window()["draft"] == TEXTS[7] + " --unfinished" and c.has("Save this text or cancel it first."))
    c.picture("not-yet")


@feature
def use_what_you_copied(b, me):
    """What was just copied elsewhere is offered for an empty key."""
    c = Copy(b, me, old=TEXTS[:3]).start()
    c.clipboard("copied elsewhere")
    c("open")
    said = c("press", "g")
    c.check("it is in the box and selected", said["draft"] == "copied elsewhere" and said["selected"] == "copied elsewhere")
    c.picture("offered")
    c("type", "typed over it")
    c.check("typing replaces it", c.window()["draft"] == "typed over it")
    c("press", "cmd+a", "delete")
    c("click", "Use what you copied")
    c.check("the button brings it back", c.window()["draft"] == "copied elsewhere")
    c("press", "esc"); c("press", "shift+1")
    c("type", " and typed"); c("click", "Use what you copied"); c("press", "cmd+z", fine=False)
    c.check("⌘Z brings back what was typed", c.window()["draft"] == TEXTS[0] + " and typed")
    c("click", "Use what you copied"); c("press", "return")
    c.check("it can replace a text", c.file("1") == "copied elsewhere")
    c.clipboard("a password", private=True)
    c.check("a private clipboard is never offered", c("press", "f")["draft"] == "" and not c.has("Use what you copied"))
    c("press", "esc"); c("press", "2"); c("open")
    c.check("nor is what Tuck copied itself", c("press", "f")["draft"] == "")


@feature
def delete_and_undo(b, me):
    """A deleted text comes back to its own key, also after Tuck was closed."""
    c = Copy(b, me, old=TEXTS).start()
    c("open"); c("press", "shift+q"); c("click", "Delete")
    c.check("the key is empty", c.file("Q") is None and c.has("Deleted “NL00"))
    c.picture("deleted")
    c("click", "Undo")
    c.check("Undo brings it back", c.file("Q") == TEXTS[5])
    c("press", "cmd+shift+z")
    c.check("⇧⌘Z deletes it again", c.file("Q") is None)
    c("press", "cmd+z")
    c.check("⌘Z brings it back again", c.file("Q") == TEXTS[5])
    c("press", "shift+w"); c("click", "Delete")
    c("quit"); c.process.wait(5)
    c.start(); c("open"); c("press", "cmd+z")
    c.check("also after a restart", c.file("W") == TEXTS[6])
    c("press", "shift+w"); c("click", "Delete")
    c("press", "w"); c("press", "cmd+a"); c("type", "something else"); c("press", "return")
    c("press", "cmd+z", "cmd+z")
    c.check("a key that was used again: the new text goes first, then the old one returns", c.file("W") == TEXTS[6])
    c("press", "cmd+z")
    c.check("with nothing left it says so", c.has("nothing to undo"))


@feature
def move_and_swap(b, me):
    """A text goes to another key. Two texts trade places."""
    c = Copy(b, me, old=TEXTS).start()
    c("open"); c("press", "shift+q"); c("click", "Move")
    c.picture("moving")
    c.check("it asks where to", c.window()["screen"] == "moving" and c.has("Press the key it should move to"))
    c("press", "b")
    c.check("it moved", c.file("Q") is None and c.file("B") == TEXTS[5] and c.has("Moved to B."))
    c("press", "cmd+z")
    c.check("⌘Z moves it back", c.file("Q") == TEXTS[5] and c.file("B") is None)
    c("press", "shift+q"); c("click", "Move"); c("click", "Move to W")
    c.check("on a key with a text they swap", c.file("Q") == TEXTS[6] and c.file("W") == TEXTS[5] and c.has("Swapped Q and W."))
    c.picture("swapped")
    c("click", "Undo")
    c("drag", "1", "Z")
    c.check("dragging moves", c.file("1") is None and c.file("Z") == TEXTS[0])
    c("drag", "2", "3")
    c.check("dragging onto a text swaps", c.file("2") == TEXTS[2] and c.file("3") == TEXTS[1])
    c("press", "shift+4"); c("click", "Move"); c("press", "esc")
    c.check("Esc moves nothing", c.file("4") == TEXTS[3])
    c("press", "shift+4"); c("type", "x")
    c.check("Move isn’t offered while words aren’t saved", not c.has("Move"))


@feature
def saving_fails(b, me):
    """When a text can't be saved, the words stay and nothing claims to be saved."""
    c = Copy(b, me, old=TEXTS).start()
    c("open"); c("press", "shift+1"); c("press", "cmd+a"); c("type", TEXTS[1]); c("press", "return")
    c.check("a text that is on another key isn’t saved twice", c.has("This text is already on 2.") and c.file("1") == TEXTS[0])
    c.picture("twice")
    c("press", "cmd+a"); c("type", "new words")
    c("put", "1", "by another copy"); c("press", "return")
    c.check("a text that changed meanwhile isn’t written over", c.file("1") == "by another copy" and c.has("Meanwhile 1 got “by another copy”") and c.window()["draft"] == "new words")
    c.picture("meanwhile")
    c("press", "return")
    c.check("until you say so again", c.file("1") == "new words")
    c("press", "shift+1"); c("press", "cmd+a"); c("type", TEXTS[6]); c("delete", "W"); c("press", "return")
    c.check("a text that is no longer on the other key can be saved", c.file("1") == TEXTS[6])
    c("put", "W", "café"); c("press", "shift+1"); c("press", "cmd+a"); c("type", "cafe\u0301"); c("press", "return")
    c.check("two texts that only look the same are two", c.file("1") == "cafe\u0301")
    os.chmod(c.home, 0o500); os.chmod(c.home + "/keys", 0o500)
    try:
        c("press", "shift+2"); c("press", "cmd+a"); c("type", "can’t be written"); c("press", "return")
        c.check("a folder that can’t be written: it says so and keeps the words", c.has("isn’t allowed to write") and c.window()["draft"] == "can’t be written" and c.file("2") == TEXTS[1])
        c.picture("locked-folder")
        c("close"); c("open")
        c.check("also after closing", c.window()["draft"] == "can’t be written")
    finally:
        os.chmod(c.home, 0o700); os.chmod(c.home + "/keys", 0o700)
    c("press", "return")
    c.check("the next try saves them", c.file("2") == "can’t be written")
    said = c("put", "3", "-", input="x" * 1_000_001, fine=False)
    c.check("a text over 1 MB is refused", said["error"] == "long")


@feature
def full_disk(b, me):
    """A disk that is really full."""
    c = Copy(b, me)
    image, at = f"{b.box}/{me}.dmg", f"{b.box}/{me}-disk"
    made = sh("hdiutil", "create", "-size", "2m", "-fs", "HFS+", "-volname", "tuckfull", image)
    c.check(f"a small disk ({made.stderr.strip()})", made.returncode == 0)
    c.check("mounted out of sight", sh("hdiutil", "attach", image, "-nobrowse", "-mountpoint", at).returncode == 0)
    try:
        c.home = c.env["TUCK_TEST"] = at + "/t"
        c("put", "Q", "safe"); c("put", "W", "also safe")
        c.start(); c("open")
        filler = os.open(at + "/filler", os.O_WRONLY | os.O_CREAT)
        for size in (65536, 4096, 512):
            try:
                while os.write(filler, b"x" * size):
                    pass
            except OSError:
                pass
        os.close(filler)
        c.note(sh("df", "-k", at).stdout)
        c("press", "shift+q"); c("press", "cmd+a"); c("type", "y" * 9000); c("press", "return")
        c.check("it says that the disk is full", c.has("Your disk is full"))
        c.picture("full")
        c.check("the old text is whole", c.file("Q") == "safe" and c.file("W") == "also safe")
        c.check("the words are still in the box", len(c.window()["draft"]) == 9000)
        os.remove(at + "/filler")
        c("press", "return")
        c.check("with room again they are saved", c.file("Q") == "y" * 9000)
    finally:
        c.end()
        sh("hdiutil", "detach", at, "-force")


@feature
def see_the_whole_text(b, me):
    """Long texts, many lines, emoji and text from right to left."""
    long = "A long text about nothing. " * 400
    c = Copy(b, me, old=[long, "\n".join(f"line {i}" for i in range(300)), TEXTS[8], TEXTS[9], "word" * 200, TEXTS[1]]).start()
    c("open"); c("close"); c("open")
    c.picture("all")
    c("point", "1")
    c.check("pointing at a key shows more of it below", c.has("A long text about nothing. " * 5))
    c.picture("pointed")
    c("point", "3"); c.picture("right-to-left")
    for key, text in (("1", long.strip()), ("2", "\n".join(f"line {i}" for i in range(300))), ("4", TEXTS[9]), ("3", TEXTS[8])):
        c("open"); c("press", key)
        c.check(f"{key} is copied whole, {len(text)} characters", c.clipboard()["text"] == text)
        c.until("closed", lambda: not c.window()["open"], 1)
    c("open"); c("press", "shift+2"); c.picture("many-lines")


@feature
def arrows_and_tab(b, me):
    """Everything can be reached without the pointer."""
    c = Copy(b, me, old=TEXTS).start()
    c("open")
    c.check("→ goes to the first key", c("press", "right")["focus"].startswith("1:"))
    c.check("↓ goes down a row", c("press", "down")["focus"].startswith("Q:"))
    c.check("its text shows below", c.has(TEXTS[5]))
    c.picture("focus")
    c("press", "return")
    c.check("Return copies it", c.clipboard()["text"] == TEXTS[5])
    c.until("closed", lambda: not c.window()["open"], 1)
    c("open"); c("press", "tab", "tab")
    c.check("Tab goes to the pencil", c.window()["focus"] == "Change 1")
    c.check("Return presses it", c("press", "return")["screen"] == "editing")
    c("press", "tab")
    walked = [c.window()["focus"]] + [c("press", "tab")["focus"] for _ in range(3)]
    c.check(f"Tab leaves the text box for the buttons: {walked}", {"Move", "Delete", "Cancel", "Save"} <= set(walked))
    c("press", "esc"); c("press", "shift+tab")
    c.check("⇧Tab goes backwards", c.window()["focus"] == "Settings")


@feature
def letters_of_your_keyboard(b, me):
    """The place of a key counts, and it shows the letter that is printed there."""
    for name, layout, want in (("french", "com.apple.keylayout.French", {"Q": "A", "W": "Z", "A": "Q", "Z": "W", "1": "1", "5": "5"}),
                               ("german", "com.apple.keylayout.German", {"Z": "Y", "Q": "Q"}), ("dvorak", "com.apple.keylayout.Dvorak", {"Q": "'", "W": ",", "S": "O"})):
        c = Copy(b, me, name, old=TEXTS, TUCK_LAYOUT=layout).start()
        letters = c("state")["letters"]
        c.check(f"{name}: {letters}", all(letters[k] == v for k, v in want.items()))
        c("open"); c.picture(name)
        c("press", "q")
        c.check("the key at Q’s place still copies Q’s text", c.clipboard()["text"] == TEXTS[5])


    c = Copy(b, me, "turkish", TUCK_LAYOUT="com.apple.keylayout.Turkish").start()
    letters = c("state")["letters"]
    c.check(f"turkish: I and İ are two keys: {letters}", letters["R"] == "I" and letters["S"] == "İ")
    c("put", "R", "text of R"); c("put", "S", "text of S")
    c("open"); c.picture("turkish"); c("press", "right", "down", "down", "right", "shift+return")
    c.check("the arrows reach the second", c.window()["draft"] == "text of S")


@feature
def shortcut(b, me):
    """Another shortcut than ⌥T."""
    if b.locked():
        return "skipped"
    with b.keys:
        c = Copy(b, me, old=TEXTS).start()
        c("open"); c("press", "cmd+comma")
        c.check("⌘, opens Settings, which says what ⌥T would type", c.window()["screen"] == "settings" and c.has("types †"))
        c.picture("settings")
        c("click", "Change")
        c.picture("recording")
        c.check("it waits for keys", c.has("Press the new keys"))
        c("press", "a")
        c.check("a bare letter is no shortcut", c.has("Press the new keys"))
        c("press", "ctrl+alt+shift+cmd+f14")
        c.check("the new one shows", c.has("⌃⌥⇧⌘F14"))
        c("click", "Done"); c("press", "esc"); c.post(done=lambda: c.window()["open"])
        c.until("and works", lambda: c.window()["open"], 3)
        other = Copy(b, me, "holder")
        holder = subprocess.Popen([b.tools, "hold", "105", "9e0000"], stdout=subprocess.PIPE)
        holder.stdout.readline()
        try:
            c("press", "cmd+comma"); c("click", "Change"); c("press", "ctrl+alt+shift+cmd+f13")
            c.check("one that another app keeps is refused, and the old one stays", c.has("F13 is used by another app, so ⌃⌥⇧⌘F14 stays"))
            c.picture("taken")
            c("click", "Change"); c("press", "esc")
            c.check("Esc keeps the old one", c.has("⌃⌥⇧⌘F14") and c.window()["screen"] == "settings")
            c("click", "Change"); c("press", "ctrl+f7")
            c.check("so is one that macOS uses", c.has("⌃F7 is used by"))
        finally:
            holder.kill(); holder.wait()
        c("click", "Change")
        c("click", "Done"); c("press", "esc"); c.post(done=lambda: c.window()["open"])
        c.until("the old one still works", lambda: c.window()["open"], 3)
        c.end()


@feature
def settings(b, me):
    """The switches, Show in Finder and Quit."""
    c = Copy(b, me, old=TEXTS).start()
    c("open"); c("click", "Settings"); c("click", "Open when you log in")
    c.check("opening at login is on", "Open when you log in" in c.window()["on"] and c("state")["settings"]["login"])
    c("click", "Open when you log in")
    c.check("and off", not c("state")["settings"]["login"])
    c("click", "Pocket in the menu bar")
    c.check("the pocket is on", c("state")["settings"]["pocket"])
    c.picture("on")
    c("click", "Pocket in the menu bar"); c("press", "tab", "tab", "tab", "space")
    c.check("the keyboard works a switch too", c("state")["settings"]["pocket"])
    c("click", "Pocket in the menu bar")
    c("click", "Show in Finder")
    c.check("Finder gets the first text’s file", c.has(f"{c.home}/keys/1.txt"))
    c("click", "Change"); c("click", "Done"); c("press", "ctrl+alt+shift+cmd+f16")
    c.check("a change of the shortcut that was left takes no keys", c("state")["settings"]["shortcut"] == "⌥T")
    c("click", "Settings"); c("click", "Change"); c("close"); c("open"); c("press", "q")
    c.check("nor does one that was closed", c.clipboard().get("text") == TEXTS[5])
    c.until("closed", lambda: not c.window()["open"], 1)
    c("open"); c("click", "Settings")
    c("click", "Done")
    c.check("Done goes back", c.window()["screen"] == "keys")
    c("click", "Settings"); c("click", "Quit Tuck", fine=False)
    c.check("Quit ends it", c.process.wait(5) == 0)


@feature
def texts_from_the_old_tuck(b, me):
    """The first Tuck's texts arrive on the keys, in their order, once."""
    c = Copy(b, me, old=TEXTS)
    before = open(c.env["TUCK_OLD"], "rb").read()
    c.start(); c("open")
    c.picture("arrived")
    c.check("it says so", c.has("Your 14 texts from the old Tuck are here.") and c.has("In the same order."))
    c.check("1 to 5, Q to T, A to F", [c.file(k) for k in KEYS] == TEXTS + [None] * 6)
    c.check("the old file is as it was", open(c.env["TUCK_OLD"], "rb").read() == before)
    c("close"); c("open")
    c.check("it says so once", not c.has("from the old Tuck"))
    many = Copy(b, me, "many", old=[f"text {i}" for i in range(23)]).start()
    many("open")
    many.check("three too many: it says so", many.has("Your 20 texts from the old Tuck are here.") and many.has("3 more found no free key"))
    many.picture("too-many")
    many("delete", "Q"); many("click", "Settings")
    many.picture("settings")
    many.check("Settings knows them too", many.has("4 texts from the old Tuck aren’t on a key"))
    many("click", "Bring over")
    many.check("one fits now", many.file("Q") == "text 5" and many.has("1 text from the old Tuck came over. 3 more"))
    bad = Copy(b, me, "bad", old='[{"id": "1", "text": "half').start()
    bad("open")
    bad.picture("unreadable")
    bad.check("a file that can’t be read: it says so", bad.window()["screen"] == "unreadable" and bad.has("can’t read the old Tuck’s file"))
    bad.check("the command line doesn’t write either", bad("put", "Q", "x", fine=False)["error"] == "old")
    bad("click", "Show in Finder")
    bad.check("Finder would show that file", bad.has("Finder would show " + bad.env["TUCK_OLD"]))
    bad("click", "Try again")
    bad.check("still not", bad.window()["screen"] == "unreadable")
    open(bad.env["TUCK_OLD"], "w").write('[{"id": "1", "text": "whole"}]')
    bad("click", "Try again")
    bad.check("a repaired file arrives", bad.file("1") == "whole" and bad.has("Your text from the old Tuck is here."))
    empty = Copy(b, me, "empty", old="{").start()
    empty("open"); empty("click", "Start with empty keys")
    empty.check("or you start empty, and the file stays", empty.window()["screen"] == "keys" and open(empty.env["TUCK_OLD"]).read() == "{" and empty.keys() == {})


@feature
def files_changed_by_others(b, me):
    """The keys follow what other programs do to the files."""
    c = Copy(b, me, old=TEXTS).start()
    c("open")
    c("put", "Q", "from the command line")
    c.until("an open panel shows it", lambda: c.has("Q: from the command line"))
    open(c.path("W") + "~", "w").write("\nfrom an editor\n\n"); os.rename(c.path("W") + "~", c.path("W"))
    c.until("a text editor’s too", lambda: c.has("W: from an editor"))
    open(c.path("W"), "w").write("written in place")
    c.until("also one that writes into the file itself", lambda: c.has("W: written in place"))
    open(c.path("E"), "wb").write(b"\xff\xfe\x00a")
    c("close"); c("open")
    c.check("a file that isn’t text shows as that", c.has("E: can’t be read"))
    c("press", "e")
    c.check("pressing it explains", c.window()["open"] and c.has("isn’t text that Tuck can read"))
    c.picture("unreadable")
    c("press", "shift+e")
    c.check("and it can’t be written over", c.window()["screen"] == "keys" and open(c.path("E"), "rb").read() == b"\xff\xfe\x00a")
    c("drag", "Q", "E")
    c.check("nor swapped away", open(c.path("E"), "rb").read() == b"\xff\xfe\x00a" and c.file("Q") == "from the command line")


@feature
def small_while_it_waits(b, me):
    """A while after closing, Tuck gives its memory back and still answers."""
    c = Copy(b, me, old=TEXTS, TUCK_PATIENCE="1")
    keys = not b.locked()
    with b.keys:
        c.start(keys=keys); c("open"); time.sleep(.3)
        used = int(b.tool("use", c.pid).split()[0])
        c("press", "shift+q"); c("type", " unfinished"); c("close"); time.sleep(1.8)
        c.check("not while words aren’t saved", not c.window().get("waiting"))
        c("open")
        c.check("they are still there", c.window()["draft"].endswith("unfinished"))
        c("press", "esc", "esc")
        c.until("then it starts over", lambda: c("window", fine=False).get("waiting") is True, 6)
        # About 2.4 MB of this is macOS's list of all apps, which it takes back when an app is installed or updated.
        c.until("under 7.5 MB in the same process", lambda: int(b.tool("use", c.pid).split()[0]) < 7500, 20)
        c.note(f"memory: {used} KB open, {b.tool('use', c.pid).split()[0]} KB waiting")
        c.check("at least 4 MB less than while open", int(b.tool("use", c.pid).split()[0]) < used - 4096)
        if keys:
            c.post(done=lambda: c.window()["open"])
            c.until("the shortcut still opens it", lambda: c.window()["open"], 3)
        c.end()


@feature
def one_at_a_time(b, me):
    """Starting Tuck twice opens the one that runs."""
    c = Copy(b, me, old=TEXTS).start()
    second = sh(b.exe, env=c.env, timeout=10)
    c.check("the second ends by itself", second.returncode == 0)
    c.until("and the first one opens", lambda: c.window()["open"], 3)
    app = subprocess.run(["osascript", "-e", f'tell application "System Events" to count (processes whose unix id is {c.pid})'], capture_output=True, text=True, timeout=10).stdout.strip()
    c.note(f"System Events sees {app} process")
    c.end()
    look, seen = b.box + "/over.dylib", c.dir + "/over.txt"
    sh("clang", "-O", "-dynamiclib", os.path.dirname(os.path.abspath(__file__)) + "/over.c", "-o", look)
    open(seen, "w").close()
    c = Copy(b, me, "over", TUCK_PATIENCE="2", DYLD_INSERT_LIBRARIES=look, OVER=seen).start()
    c.until("it starts itself over", lambda: "-rest" in open(seen).read(), 10)
    c.check("and lets go of its lock first, so it can’t take itself for a second one", "-rest free" in open(seen).read())
    c.until("it still answers", lambda: c("window", fine=False).get("waiting") is True, 3)


@feature
def names_for_voiceover(b, me):
    """Every control has a name and can be pressed by VoiceOver."""
    if b.locked():
        return "skipped"
    c = Copy(b, me, old=TEXTS).start()
    c("open")
    c.until("the panel is there", lambda: "AXButton" in b.tool("ax", c.pid), 3)
    tree = b.tool("ax", c.pid)
    open(c.dir + "/names.txt", "w").write(tree)
    c.check("all twenty keys have a name", all(re.search(rf"AXButton “{k}: ", tree) for k in KEYS))
    c.check("no button is without one", "AXButton “”" not in tree)
    c.check("pressing one by its name opens it", b.tool("ax", c.pid, "Change Q") == "0")
    c.until("the text box is there", lambda: c.window()["screen"] == "editing", 2)
    tree = b.tool("ax", c.pid)
    open(c.dir + "/names.txt", "a").write("\n" + tree)
    c.check("the text box too", "AXTextArea “Text on Q”" in tree)
    b.tool("ax", c.pid, "Cancel"); b.tool("ax", c.pid, "Settings")
    tree = b.tool("ax", c.pid)
    open(c.dir + "/names.txt", "a").write("\n" + tree)
    c.check("switches say whether they are on", re.search(r"AXCheckBox “Open when you log in” 0", tree))
    b.tool("ax", c.pid, "Open when you log in")
    c.check("and follow", re.search(r"AXCheckBox “Open when you log in” 1", b.tool("ax", c.pid)))
    b.tool("ax", c.pid, "Done"); b.tool("ax", c.pid, "Q: " + TEXTS[5])
    c.until("VoiceOver can copy", lambda: c.clipboard()["text"] == TEXTS[5], 2)


@feature
def light_and_dark(b, me):
    """Both looks of macOS."""
    for look in ("light", "dark"):
        c = Copy(b, me, look, old=TEXTS, look=look).start()
        c("open"); c("press", "esc"); c("open")
        c.picture(look)
        c("press", "shift+3"); c.picture(look + "-changing"); c("press", "esc")
        c("click", "Settings"); c.picture(look + "-settings")
    c.check("there are six pictures", len([f for f in os.listdir(c.dir) if f.endswith(".png")]) == 6)


@feature
def command_line(b, me):
    """Every command, with and without the app."""
    c = Copy(b, me, old=TEXTS)
    c.check("state", c("state")["keys"]["Q"] == TEXTS[5] and c("state")["running"] is False)
    c.check("read", c("read", "q")["text"] == TEXTS[5])
    c("put", "G", "a text"); c("put", "Z", "-", input="from\nthe input\n")
    c.check("put, also from the input", c.file("G") == "a text" and c.file("Z") == "from\nthe input")
    c("move", "G", "Q"); c("delete", "1")
    c.check("move and delete", c.file("Q") == "a text" and c.file("G") == TEXTS[5] and c.file("1") is None)
    c("undo"); c("undo")
    c.check("undo", c.file("1") == TEXTS[0] and c.file("Q") == TEXTS[5])
    c("redo")
    c.check("redo", c.file("Q") == "a text")
    c("copy", "Z")
    c.check("copy", c.clipboard()["text"] == "from\nthe input")
    c("delete", "2")
    c.check("import brings back what isn’t here", c("import")["brought"] == 1 + (TEXTS[5] not in c.keys().values()))
    for words, error in ((["read", "P"], "key"), (["read", "B"], "empty"), (["window"], "closed"), (["dance"], "usage"), (["settings", "shortcut", "nope"], "usage")):
        c.check(f"{words} says {error}", c(*words, fine=False)["error"] == error)
    for words in (["settings", "shortcut", "shift+g"], ["settings", "pocket", "true"], ["settings", "login", "yes"]):
        c.check(f"{words} is refused", c(*words, fine=False).get("error") == "usage")
    c.check("any key can be named", c("settings", "shortcut", "ctrl+alt+shift+cmd+l")["settings"]["shortcut"] == "⌃⌥⇧⌘L")
    said = sh(b.exe, "put", "B", "-", env=c.env, input="caf\udce9", errors="surrogateescape", timeout=30).stdout
    c.check(f"bytes that aren’t text are refused: {said}", '"ok":false' in said and c.file("B") is None)
    for settings in ('{"shortcut":{"code":-1,"held":0},"pocket":false}', '{"shortcut":{"code":70000,"held":2048},"pocket":false}', '{"shortcut":{"code":5,"held":0},"pocket":false}'):
        open(c.home + "/settings.json", "w").write(settings)
        said = sh(b.exe, "state", env=c.env, timeout=30).stdout
        c.check(f"with settings that make no sense it uses ⌥T: {settings}", '"shortcut":"⌥T"' in said)
    first = Copy(b, me, "first", old=["old one", "old two"])
    first.check("before the first start the old texts are there too", first("read", "1", fine=False).get("text") == "old one")
    c("settings", "shortcut", "ctrl+alt+shift+cmd+f16")
    c.check("settings", c("settings", "pocket", "off")["settings"]["shortcut"] == "⌃⌥⇧⌘F16")
    c.check("help", "tuck state" in sh(b.exe, "help").stdout)
    mode = [oct(os.stat(p).st_mode & 0o777) for p in (c.home, c.home + "/keys", c.path("Q"))]
    c.check(f"only this user can open the files: {mode}", mode == ["0o700", "0o700", "0o600"])
    c.start()
    c.check("so is the door", oct(os.stat(c.home + "/door").st_mode & 0o777) == "0o600")
    c.check("quit", c("quit")["ok"] and c.process.wait(5) == 0)


@feature(screen=True)
def in_front(b, me):
    """With a window in front: the keyboard goes to the panel and back, and the app in front stays in front."""
    front, typist = b.tool("front"), b.tool("focus")
    with b.keys:
        c = Copy(b, me, old=TEXTS, TUCK_SHOW="1").start(keys=True)
        c.note(f"in front: {front}, with the keyboard: process {typist}")
        c.post(done=lambda: c.window()["open"]); c.until("the panel is on the screen", c.seen, 3)
        c.until("the panel has the keyboard", lambda: b.tool("focus") == str(c.pid), 1)
        c.check("the app in front stayed in front", b.tool("front") == front)
        shot(b, c, "panel")
        # A plain key is only sent while the panel has the keyboard, so it can't end up in another app.
        # macOS used to take the keyboard away again within half a second of the first opening, and the panel then closed itself.
        time.sleep(.8)
        c.check("a moment later it still has it", c.seen() and b.tool("focus") == str(c.pid))
        c.post("12", "0")
        c.until("a real Q copies", lambda: c.clipboard().get("text") == TEXTS[5], 1)
        c.check("the keyboard is back while the key is still lit", b.tool("focus") == typist)
        c.until("then the panel goes", lambda: not c.seen(), 1)
        c.check("and the app in front is the same", b.tool("front") == front)
        c.post(done=lambda: c.window()["open"]); c.until("it opens again", c.seen, 3); c.post()
        c.until("and the shortcut closes it", lambda: not c.seen(), 1)
        c.check("the keyboard is back then too", b.tool("focus") == typist)
        c("open"); time.sleep(1)
        c.note(f"memory with the panel really on the screen: {b.tool('use', c.pid).split()[0]} KB")
        c("press", "shift+q"); c("type", " and more"); time.sleep(1)
        c.note(f"memory while a text is changed there: {b.tool('use', c.pid).split()[0]} KB")
        c("press", "esc"); c("close")
        c.end()


def shot(b, c, name):
    """Takes only Tuck's own window, never what is behind it."""
    number = b.tool("windows", c.pid).splitlines()[0].split()[5]
    c.check(f"a picture of the {name}", sh("screencapture", "-x", "-o", f"-l{number}", f"{c.dir}/{name}.png").returncode == 0)


@feature(screen=True)
def pocket(b, me):
    """The pocket in the menu bar."""
    c = Copy(b, me, old=TEXTS, TUCK_SHOW="1")
    c("settings", "pocket", "on")
    c.start()
    c.until("it is in the menu bar", lambda: "“Tuck”" in b.tool("ax", c.pid), 3)
    open(c.dir + "/names.txt", "w").write(b.tool("ax", c.pid))
    time.sleep(6)
    c.note(f"memory while it waits in the menu bar: {b.tool('use', c.pid).split()[0]} KB")
    c.check("pressing it", b.tool("ax", c.pid, "Tuck", "bar") == "0")
    c.until("opens the panel", c.seen, 2)
    shot(b, c, "panel")
    b.tool("ax", c.pid, "Tuck", "bar")
    c.until("and closes it", lambda: not c.seen(), 2)
    c("settings", "pocket", "off")
    c.until("switched off, it is gone", lambda: "“Tuck”" not in b.tool("ax", c.pid), 3)
    c.end()
