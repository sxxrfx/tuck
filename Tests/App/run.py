#!/usr/bin/env python3
"""Tries what only the real app can show: real presses, the real clipboard, the drawn panel, starting and starting over.

  run.py [--app PATH] [WORDS OF A TEST'S NAME…]     about ten seconds, all out of sight
  run.py --screen [--wait HOURS]                    the two that need the panel in front. Ask the person at this Mac first.
  run.py --try                                      a copy that stays until Return, to look around by hand
  run.py --first                                    ends at the first test that fails, as faults.py needs no more

Three copies of Tuck run at most, each with a folder and a clipboard of its own, and every test puts its copy back as it was.
Pictures, and each command with its answer, go to build/made/seen. While the screen is locked macOS passes on no presses, so this ends with 3.
"""
import fcntl, functools, json, os, re, shutil, signal, socket, stat, subprocess, sys, tempfile, threading, time

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
MADE = REPO + "/build/made"
KEYS = "12345QWERTASDFGZXCVB"
TEXTS = ["me@example.com", "https://www.example.com/meet/sam-and-robin", "Hi Sam,\n\nThanks for your message. I will look at it tomorrow and write back.\n\nRobin", "+31 6 12345678",
         "12 Canal Street\n1011 AB Amsterdam", "NL00 BANK 0123 4567 89", "https://github.com/example/project/issues/new", "git log --oneline --graph --all", "שלום, תודה על ההודעה",
         "👩‍👩‍👧‍👦 see you there 🎉", "VAT NL001234567B01", "Best wishes,\nRobin", "ssh robin@server.example.com", "Please find the invoice attached. The payment term is 30 days."]
F13, F14, F15 = ("105", "9e0000"), ("107", "9e0000"), ("113", "9e0000")  # With ⌃⌥⇧⌘. Another project’s checks press F16 to F20 the same way.
PRIVATE = "org.nspasteboard.ConcealedType"


def sh(*words, **more):
    return subprocess.run([str(w) for w in words], capture_output=True, text=True, **more)


def tools():
    """The helper that asks macOS, and what is put into a Tuck to watch it start over. Built when they changed."""
    os.makedirs(MADE, exist_ok=True)
    for name, words in (("mac", ["-fobjc-arc", "-Wno-everything", HERE + "/mac.m", "-framework", "AppKit", "-framework", "Carbon"]), ("over", ["-dynamiclib", HERE + "/over.c"])):
        made, source = f"{MADE}/{name}", HERE + ("/mac.m" if name == "mac" else "/over.c")
        if not os.path.exists(made) or os.path.getmtime(made) < os.path.getmtime(source):
            said = sh("clang", "-O", *words, "-o", made)
            if said.returncode:
                raise SystemExit(said.stderr)
    return MADE + "/mac"


class Mac:
    """One helper that stays, as starting it anew takes longer than most answers."""

    def __init__(self):
        self.process = subprocess.Popen([tools(), "-"], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)

    def __call__(self, *words):
        self.process.stdin.write(json.dumps([str(w) for w in words]) + "\n")
        self.process.stdin.flush()
        said = ""
        for line in self.process.stdout:
            if line[0] == "\1":
                return said.strip()
            said += line
        raise AssertionError("the helper ended")

    @property
    def locked(self):
        return self("locked").split()[0] == "1"


class Tuck:
    """One copy, with all that a test does to it."""
    all = []

    def __init__(self, box, name, app, seen, mac, keys=None, **env):
        self.home, self.old, self.exe, self.mac, self.keys, self.process = f"{box}/{name}", f"{box}/{name}.json", app + "/Contents/MacOS/tuck", mac, keys, None
        self.board, self.seen, self.looked, self.began = f"tuck-test-{os.path.basename(box)}-{name}", seen, 0, time.time()
        self.diary = open(f"{seen}/{name}.txt", "w")
        self.env = {**os.environ, "TUCK_TEST": self.home, "TUCK_OLD": self.old, "TUCK_CLIPBOARD": self.board, **env}
        self.env.pop("MallocSpaceEfficient", None)  # Tuck sets it itself. A shell that hands it down hides it when Tuck doesn't.
        Tuck.all.append(self)

    def note(self, line):
        self.diary.write(f"{time.time() - self.began:7.3f} {line}\n")

    def run(self, *words, input=None, raw=False):
        """From a shell, as a person would."""
        said = subprocess.run([self.exe, *words], env=self.env, input=input if raw or input is None else input.encode(), capture_output=True, timeout=60)
        self.note(f"$ tuck {' '.join(words)}\n  {said.stdout.decode()[:3000]}")
        return said.returncode, said.stdout.decode()

    def __call__(self, *words):
        """While it starts itself over, a command gets no answer, and a person is told so. What can be said twice is said again."""
        if self.keys and words[0] in ("open", "close", "reload"):
            return until(lambda: self.answer(*words), f"it doesn’t answer to {words[0]}")
        return self.ask(*words)

    def answer(self, *words):
        try:
            return self.ask(*words)
        except (ConnectionError, FileNotFoundError):
            return {}

    def ask(self, *words, seconds=30):
        """Through the socket that the command line uses."""
        with socket.socket(socket.AF_UNIX) as line:
            line.settimeout(seconds)
            line.connect(self.home + "/door")
            line.sendall(json.dumps(words).encode() + b"\n")
            said = b""
            while not said.endswith(b"\n"):
                more = line.recv(1 << 20)
                if not more:
                    raise ConnectionError("no answer")
                said += more
        self.note(f"> {' '.join(words)}\n  {said.decode()[:3000].strip()}")
        return json.loads(said)

    def window(self):
        """Nothing while it starts or starts itself over."""
        return self.answer("window")

    def do(self, *all):
        """Commands in a row, each a line. Gives the last answer."""
        for words in all:
            said = self(*words.split(" ", 1)) if words.split(" ")[0] in ("type", "click", "right-click", "point") else self(*words.split(" "))
            fine(said["ok"], f"{words}: {said}")
        return said

    def start(self, *words):
        self.process = subprocess.Popen([self.exe, *words], env=self.env, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=self.diary)
        until(lambda: self.window().get("ok"), "it doesn’t answer after its start")
        return self

    def end(self):
        if self.process and self.process.poll() is None:
            self.process.kill()
            self.process.wait()

    def fresh(self, texts=TEXTS, old=None, more={}, begun=True):
        """Puts everything back as after a first start with these texts, and opens the panel."""
        for _ in range(5):
            now = until(self.window, "it doesn’t answer")
            if now.get("waiting") or now["screen"] in ("keys", "unreadable"):
                break
            self("press", "esc")
        self("close")
        for folder in ("keys", "undo"):
            shutil.rmtree(f"{self.home}/{folder}", ignore_errors=True)
        for name in (self.home + "/login", self.old):
            if os.path.exists(name):
                os.remove(name)
        if old is not None:
            open(self.old, "w").write(old if isinstance(old, str) else json.dumps([{"id": str(i), "text": t} for i, t in enumerate(old)]))
        if begun:
            os.mkdir(self.home + "/keys", 0o700)
            for key, text in {**dict(zip(KEYS, texts)), **more}.items():
                open(self.path(key), "w", newline="").write(text)
        self.settings(self.keys)
        self.mac("board", self.board, "")
        self.looked = int(self.mac("count", self.board))
        self.do("open")

    def settings(self, keys):
        path = self.home + "/settings.json"
        new = json.dumps({"pocket": False, **({"shortcut": {"code": int(keys[0]), "held": 6912}} if keys else {})})
        if not os.path.exists(path) or open(path).read() != new:
            open(path, "w").write(new)
            self("reload")

    def path(self, key):
        return f"{self.home}/keys/{key}.txt"

    def file(self, key):
        return open(self.path(key), newline="").read() if os.path.exists(self.path(key)) else None

    @property
    def copied(self):
        return json.loads(self.mac("board", self.board))

    def copy(self):
        """What was copied since the last look, right or wrong. macOS gives every program a view of its own, and on a busy Mac it can lag:
        of two programs that looked at the same moment, one still had the text before and its number. So this waits for the next number."""
        until(lambda: int(self.mac("count", self.board)) > self.looked and self.copied["text"], "nothing arrives on the clipboard")
        self.looked = int(self.mac("count", self.board))
        return self.copied

    def closes(self):
        until(lambda: not self.window().get("open", True), "the panel doesn’t close by itself")

    def shows(self, *names):
        now = self("window")
        for name in names:
            fine(any(name in n for n in now["names"]), f"nothing shows “{name}”, only {now['names']}")

    def press(self, keys, done):
        """A real press for the whole Mac. A busy Mac loses some, so it is sent again if macOS passed it to nobody, but never if only Tuck missed it."""
        for _ in range(8):
            if self.mac("post", *keys, 1, "count").split()[1] == "1" or done():
                return until(done, f"macOS passed on {keys} and nothing came of it")
            self.note("macOS passed this press to nobody")
        raise AssertionError("macOS passes on no key presses now")

    def paints(self, name, *wanted):
        """Takes a picture and looks at places in it: a colour that has to fill the place, and how much else is there, in percent."""
        path = f"{self.seen}/{self.home.rsplit('/')[-1]}-{name}.png"
        self.do(f"screenshot {path}")
        said = self.mac("paint", path, *(",".join(map(str, place)) + ("" if isinstance(most, int) else "," + colour) for _, place, colour, _, most in wanted)).splitlines()
        for (what, _, colour, least, most), line in zip(wanted, said):
            if most is None:
                fine(float(line) >= least, f"{name}: {what} has {line} % of {colour}, not {least}")
            else:
                got, ink = line.split()
                far = sum(abs(int(got[i:i + 2], 16) - int(colour[i:i + 2], 16)) for i in (0, 2, 4))
                fine(far < 24, f"{name}: {what} is {got}, not {colour}")
                fine(least <= float(ink) <= most, f"{name}: {what} has {ink} % of something else, not {least} to {most}")


class Failed(Exception):
    pass


def fine(so, what):
    if not so:
        raise Failed(what)


PATIENCE, enough = 30, threading.Event()


def until(test, what, seconds=None):
    """Waits for something to happen. The end is far away, as it only counts when something is broken."""
    seconds = seconds or PATIENCE
    end = time.time() + seconds
    while True:
        if enough.is_set():
            raise Failed("not tried any further")
        got = test()
        if got:
            return got
        if time.time() > end:
            raise Failed(f"{what} ({seconds} s)")
        time.sleep(.004)


LANES = {"panel": [], "keys": [], "shell": [], "screen": []}


def test(lane, name, unlocked=False):
    def add(work):
        LANES[lane].append((name, work, unlocked))
        return work
    return add


grabbing = threading.Lock()


def alone(work):
    """For a moment after its shortcut a copy takes the letters of the whole Mac, so meanwhile no other test may press one."""
    @functools.wraps(work)
    def with_it(t):
        with grabbing:
            work(t)
    return with_it


# ———————————————————————————————————————— The panel, in one copy that starts once

@test("panel", "it waits without a window, and nobody else can open its files")
def waits(t):
    fine(t("window") == {"ok": True, "open": False, "waiting": True}, "it isn’t waiting")
    fine(t.mac("windows", t.process.pid) == "", "it has a window")
    t.run("put", "G", "a text")
    modes = {name: oct(stat.S_IMODE(os.stat(f"{t.home}/{name}").st_mode)) for name in ("", "keys", "undo", "keys/G.txt", "undo/000000001.done", "door", "running")}
    fine(all(mode == ("0o700" if name in ("", "keys", "undo") else "0o600") for name, mode in modes.items()), f"others can open {modes}")


@test("panel", "starting Tuck a second time opens the first")
def second(t):
    code, _ = t.run()
    fine(code == 0, f"the second ended with {code}")
    until(lambda: t("window")["open"], "the first doesn’t open")
    t("close")
    code, _ = t.run()
    until(lambda: t("window")["open"], "with its window built, the first doesn’t open")


def cap(key, x=0, y=0, w=108, h=77):
    at = KEYS.index(key)
    return 14 + (0, 14, 26, 48)[at // 5] + at % 5 * 114 + x, 14 + at // 5 * 83 + y, w, h


LIGHT = dict(body="f4f2ec", cap="ffffff", well="e5e1d6", go="bf3f0a", off="8c8778")
DARK = dict(body="13161f", cap="262b38", well="07080b", go="fff3e2", off="687087")


def looks(t, c):
    """Not only a picture for a person to look at: the colours and the words are where they belong."""
    long = "\n".join(f"line {i}" for i in range(300))
    t.fresh(more={"4": "A long text about nothing. " * 400, "F": long})
    full, empty = [k for k in KEYS[:14]], [k for k in KEYS[14:]]
    t.paints("keys", ("the panel", (2, 100, 8, 100), c["body"], 0, 1), *((f"{k}’s letter", cap(k, 9, 7, 14, 15), c["cap"], 8, 60) for k in full), *((f"{k}’s text", cap(k, 9, 24, 92, 45), c["cap"], 4, 60) for k in full),
             *((f"{k}, empty", cap(k, 9, 24, 92, 45), c["well"], 0, 0) for k in empty), *((f"{k}’s letter", cap(k, 9, 7, 14, 15), c["well"], 8, 60) for k in empty),
             *((f"below {k}’s text", cap(k, 9, 70, 92, 6), c["cap"], 0, 0) for k in full), ("the line below", (18, 361, 230, 17), c["body"], 8, 60), ("the gear", (596, 354, 30, 30), c["body"], 4, 50))
    t.do("hold shift")
    t.paints("holding-shift", *((f"{k}’s pencil", cap(k, 81, 3, 24, 24), c["go"], 1, None) for k in full))
    t.do("hold nothing")
    t.paints("not-holding", *((f"{k}’s corner", cap(k, 81, 3, 24, 20), c["cap"], 0, 1) for k in full))
    t.do("press right", "press down")
    t.paints("arrows", ("the ring around Q", cap("Q", 20, -3, 60, 2), c["go"], 70, None), ("the ring around 1", cap("1", 40, 78, 60, 2), c["body"], 90, None), ("Q’s text below", (18, 361, 150, 17), c["body"], 8, 60))
    t.do("press shift+3")
    t.paints("changing", ("the text box", (140, 20, 480, 316), c["cap"], .5, 40), ("Save", (580, 356, 44, 26), c["go"], 4, 50), ("the key", cap("1", 9, 7, 14, 15), c["cap"], 5, 60))
    t.do("click Move")
    t.paints("moving", ("3, which moves", cap("3", 60, 4, 44, 12), c["go"], 0, 5), ("the others", cap("4", 60, 4, 44, 12), c["cap"], 0, 5))
    t.do("press esc", "click Settings", "click Open when you log in")
    t.paints("settings", ("login, on", (600, 104, 6, 8), c["go"], 0, 60), ("the pocket, off", (606, 152, 6, 8), c["off"], 0, 60), ("the words", (20, 101, 300, 18), c["body"], 2, 50))
    t.do("click Done", "press q")
    t.paints("copied", ("Q, lit", cap("Q", 60, 4, 44, 12), c["go"], 0, 5), ("W, not", cap("W", 60, 4, 44, 12), c["cap"], 0, 5))


@test("panel", "the panel is drawn, light")
def light(t):
    looks(t, LIGHT)
    t.fresh([], old=TEXTS, begun=False)
    t.shows("Your 14 texts from the old Tuck are here.", "In the same order.")
    t.paints("arrived", ("the panel", (2, 100, 8, 100), "fff3e2", 0, 1), ("large words", (17, 342, 480, 30), "fff3e2", 8, 60))
    t.fresh([])
    t.shows("Press a key to put a text on it.")
    t.paints("empty", ("the panel", (2, 100, 8, 100), "fff3e2", 0, 1), ("a large letter", cap("G", 9, 6, 60, 64), "f0e2cd", 8, 60))


@test("panel", "a key copies its whole text to the real clipboard with the private mark, and the panel closes")
def copies(t):
    long, lines = "A long text about nothing. " * 400, "\n".join(f"line {i}" for i in range(300))
    t.fresh(more={"4": long, "F": lines, "B": "x" * 1_000_000})
    for way, key, text in (("press e", "E", TEXTS[7]), ("press alt+r", "R", TEXTS[8]), ("click T", "T", TEXTS[9]), ("press 4", "4", long.strip()), ("press f", "F", lines), ("press b", "B", "x" * 1_000_000)):
        said = t.do("open", way)
        fine(said["copied"] == key, f"{way}: {key} isn’t lit")
        got = t.copy()
        fine(got["text"] == text, f"{way}: the clipboard has {got['text'][:80]!r}")
        fine(got["types"][:1] == [PRIVATE], f"{way}: clipboard managers would see it before its mark: {got['types']}")
        t.closes()
    t.do("open", "press right", "press down", "press down", "press return")
    fine(t.copy()["text"] == TEXTS[10], "the arrows and Return copy something else")
    t.do("open", "press esc")
    fine(not t("window")["open"], "Esc doesn’t close it")
    t.do("open", "press cmd+w")
    fine(not t("window")["open"], "⌘W doesn’t close it")


@test("panel", "a text is typed, pasted and saved")
def types(t):
    t.fresh([])
    said = t.do("press g")
    fine(said["screen"] == "editing" and said["draft"] == "", f"an empty key gives {said}")
    t.do("type first line", "press shift+return", "type second line “quoted” -- as typed", "press return")
    fine(t.file("G") == "first line\nsecond line “quoted” -- as typed", f"Return saved {t.file('G')!r}")
    t.shows("Saved on G.")
    t.do("right-click B", "type with the button", "click Save")
    fine(t.file("B") == "with the button", f"Save saved {t.file('B')!r}")
    t.mac("board", t.board, "pasted\nin two lines")
    t.do("press v", "press cmd+a", "press cmd+v", "press return")
    fine(t.file("V") == "pasted\nin two lines", f"⌘V pasted {t.file('V')!r}")
    t.do("press z", "press cmd+a", "type  ", "press return")
    fine(t("window")["screen"] == "editing" and t.file("Z") is None, "a space was saved")
    t.do("click Cancel")
    fine(t("window")["screen"] == "keys" and t.file("Z") is None, "Cancel doesn’t go back")


@test("panel", "⇧ and a key, the pencil and a right click open a text, and the usual keys change it")
def changes(t):
    t.fresh()
    fine(t.do("press shift+q")["draft"] == TEXTS[5], "⇧Q doesn’t open Q")
    t.shows("Q: Changing")
    t.do("press cmd+a", "type NL99 NEW", "press return")
    fine(t.file("Q") == "NL99 NEW", f"Q has {t.file('Q')!r}")
    fine(t.do("right-click E")["draft"] == TEXTS[7], "a right click doesn’t open E")
    t.do("press esc", "point W")
    fine(t.do("click Change W")["draft"] == TEXTS[6], "the pencil doesn’t open W")
    t.do("press cmd+a", "press cmd+x")
    got = t.copy()
    fine(t("window")["draft"] == "" and got["text"] == TEXTS[6] and PRIVATE in got["types"], f"⌘X cut {got}")
    fine(t.do("press cmd+z")["draft"] == TEXTS[6], "⌘Z doesn’t bring the words back")
    fine(t.do("press cmd+shift+z")["draft"] == "", "⇧⌘Z doesn’t take them away again")
    t.do("press esc")
    fine(t.file("W") == TEXTS[6], "Esc changed W")
    t.do("press shift+1", "press cmd+a", "press cmd+c")
    got = t.copy()
    fine(got["text"] == TEXTS[0] and PRIVATE in got["types"], f"⌘C copied {got}")
    fine(t.do("press right", "press delete")["draft"] == TEXTS[0][:-1], "⌫ doesn’t delete a letter")
    t.do("press cmd+comma")
    t.shows("Save this text or cancel it first.")
    t.do("close", "open")
    fine(t("window")["draft"] == TEXTS[0][:-1], "closing lost the words")


@test("panel", "what was copied elsewhere is offered, selected")
def offers(t):
    t.fresh(TEXTS[:3])
    t.mac("board", t.board, "copied elsewhere")
    said = t.do("press g")
    fine(said["draft"] == said["selected"] == "copied elsewhere", f"it offers {said['draft']!r} and selects {said['selected']!r}")
    fine(t.do("type typed over it")["draft"] == "typed over it", "typing doesn’t replace it")
    t.do("press cmd+a", "press delete")
    fine(t.do("click Use what you copied")["draft"] == "copied elsewhere", "the button doesn’t bring it back")
    t.do("press esc", "press shift+1", "type  and typed", "click Use what you copied")
    fine(t.do("press cmd+z")["draft"] == TEXTS[0] + " and typed", "⌘Z doesn’t bring back what was typed")
    t.do("click Use what you copied", "press return")
    fine(t.file("1") == "copied elsewhere", f"1 has {t.file('1')!r}")
    t.mac("board", t.board, "a password", "private")
    said = t.do("press f")
    fine(said["draft"] == "" and "Use what you copied" not in said["names"], "a private clipboard is offered")
    t.do("press esc", "press 2", "open")
    fine(t.do("press f")["draft"] == "", "what Tuck copied itself is offered")


@test("panel", "Delete, Undo, Move and dragging do what they say")
def moves(t):
    t.fresh()
    t.do("press shift+q", "click Delete")
    fine(t.file("Q") is None, "Delete leaves the file")
    t.do("click Undo")
    fine(t.file("Q") == TEXTS[5], "Undo doesn’t bring it back")
    t.do("press cmd+shift+z")
    fine(t.file("Q") is None, "⇧⌘Z doesn’t delete it again")
    t.do("press cmd+z", "press shift+q", "click Move", "press b")
    fine(t.file("Q") is None and t.file("B") == TEXTS[5], "it isn’t on B")
    t.do("press shift+b", "click Move", "click Move to W")
    fine(t.file("B") == TEXTS[6] and t.file("W") == TEXTS[5], "B and W didn’t trade")
    t.do("press shift+1", "click Move", "click Cancel", "drag 1 Z", "drag 2 3")
    fine(t.file("1") is None and t.file("Z") == TEXTS[0], "dragging to an empty key doesn’t move")
    fine(t.file("2") == TEXTS[2] and t.file("3") == TEXTS[1], "dragging onto a text doesn’t trade")
    before = [t.file(k) for k in KEYS]
    for words in ("drag 2 Settings", "drag V 4", "drag V Settings"):
        said = t.do(words)
        fine([t.file(k) for k in KEYS] == before and said["screen"] == "keys" and "copied" not in said, f"{words} did something")


@test("panel", "arrows, Tab and Return reach everything")
def walks(t):
    t.fresh()
    fine(t.do("press right")["focus"].startswith("1:"), "→ doesn’t go to 1")
    fine(t.do("press down", "press right", "press up", "press left", "press left")["focus"].startswith("1:"), "the arrows lose their way")
    fine(t.do("press down")["focus"].startswith("Q:"), "↓ doesn’t go to Q")
    t.shows(TEXTS[5])
    fine(t.do("press tab")["focus"] == "Change Q", "Tab doesn’t go to the pencil")
    fine(t.do("press return")["screen"] == "editing", "Return doesn’t press it")
    walked = [t.do("press tab")["focus"] for _ in range(6)]
    fine({"Move", "Delete", "Cancel", "Save"} <= set(walked), f"Tab in the text box goes to {walked}")
    fine(t.do("press esc", "press shift+tab")["focus"] == "Settings", "⇧Tab doesn’t go backwards")
    fine(t.do("press space")["screen"] == "settings", "Space doesn’t press it")
    fine("Open when you log in" in t.do("press tab", "press tab", "press space")["on"], "the keyboard doesn’t switch a switch")


@test("panel", "the switches and buttons in Settings work")
def switches(t):
    t.fresh()
    on = lambda: t("window")["on"]
    t.do("press cmd+comma", "click Open when you log in", "click Pocket in the menu bar")
    fine(on() == ["Open when you log in", "Pocket in the menu bar"] and os.path.exists(t.home + "/login") and json.load(open(t.home + "/settings.json"))["pocket"], f"on are {on()}")
    t.do("click Open when you log in", "click Pocket in the menu bar")
    fine(on() == [] and not os.path.exists(t.home + "/login") and not json.load(open(t.home + "/settings.json"))["pocket"], f"on are still {on()}")
    t.do("click Show in Finder")
    t.shows(f"Finder would show {t.home}/keys/1.txt")
    t.do("click Change")
    t.shows("Press the new keys", "Stop")
    t.do("click Stop", "click Change", "press esc")
    fine(t("window")["screen"] == "settings", "Esc while it waits for keys leaves Settings")
    t.do("click Change", "close", "open", "press q")
    fine(t.copy()["text"] == TEXTS[5], "closed while it waited for keys, it still takes them")
    t.closes()


@test("panel", "the old Tuck’s file can be broken, repaired, left alone, or have too much")
def arrives(t):
    t.fresh([], old='[{"id": "1", "text": "half', begun=False)
    fine(t("window")["screen"] == "unreadable", "it shows no word of the broken file")
    t.paints("unreadable", ("the words", (20, 20, 300, 20), "f4f2ec", 4, 60), ("Try again", (24, 100, 60, 26), "bf3f0a", 4, 60))
    t.do("click Show in Finder")
    t.shows(f"Finder would show {t.old}")
    t.do("click Try again")
    fine(t("window")["screen"] == "unreadable", "it goes on with a broken file")
    open(t.old, "w").write('[{"id": "1", "text": "whole"}]')
    t.do("click Try again")
    fine(t.file("1") == "whole", "the repaired file doesn’t arrive")
    t.fresh([], old="{", begun=False)
    t.do("click Start with empty keys")
    fine(t("window")["screen"] == "keys" and open(t.old).read() == "{" and os.listdir(t.home + "/keys") == [], "it doesn’t start empty, or touched the file")
    t.fresh([], old=[f"text {i}" for i in range(23)], begun=False)
    t.do("press shift+q", "click Delete", "press cmd+comma")
    t.shows("4 texts from the old Tuck aren’t on a key")
    t.do("click Bring over")
    fine(t.file("Q") == "text 5", "Bring over brings nothing")


@test("panel", "an open panel follows the files")
def follows(t):
    t.fresh()
    t.run("put", "Q", "from the command line")
    has = lambda text: lambda: text in t("window")["names"]
    until(has("Q: from the command line"), "it doesn’t show what the command line saved")
    open(t.path("W") + "~", "w").write("from an editor\n")
    os.rename(t.path("W") + "~", t.path("W"))
    until(has("W: from an editor"), "it doesn’t show a file that was replaced")
    open(t.path("W"), "w").write("written in place")
    until(has("W: written in place"), "it doesn’t show what was written into a file")
    os.remove(t.path("W"))
    until(has("W: empty, add a text"), "it still shows a file that is gone")
    open(t.path("E"), "wb").write(b"\xff\xfe\x00a")
    until(has("E: can’t be read"), "it shows something else for a file that isn’t text")
    t.do("press shift+e", "right-click E", "drag Q E")
    fine(open(t.path("E"), "rb").read() == b"\xff\xfe\x00a", "it wrote over it")
    os.chmod(t.home + "/keys", 0o500)
    try:
        t.do("press shift+2", "type  more", "press return")
        t.shows("isn’t allowed to write")
        fine(t("window")["draft"] == TEXTS[1] + " more" and t.file("2") == TEXTS[1], "a folder that can’t be written cost the words")
    finally:
        os.chmod(t.home + "/keys", 0o700)


@test("panel", "every control has a name, and VoiceOver can press it", unlocked=True)
def named(t):
    t.fresh()
    tree = lambda: t.mac("ax", t.process.pid)
    until(lambda: "AXButton" in tree(), "nothing has a name")
    all = tree()
    fine(all.count("AXButton “") == 35 and all.count("“”") == all.count("AXWindow “”"), f"a control has no name:\n{all}")
    fine(all_keys(all), f"a key has no name:\n{all}")
    fine(t.mac("ax", t.process.pid, "Change Q") == "0", "the pencil can’t be pressed")
    until(lambda: t("window")["screen"] == "editing", "pressing the pencil does nothing")
    fine("AXTextArea “Text on Q”" in tree(), f"the text box has no name:\n{tree()}")
    t.do("press esc", "press cmd+comma")
    for state in ("0", "1"):
        fine(f"AXCheckBox “Open when you log in” {state}" in tree(), f"the switch isn’t {state}:\n{tree()}")
        t.mac("ax", t.process.pid, "Open when you log in")
        until(lambda: ("Open when you log in" in t("window")["on"]) == (state == "0"), "the switch can’t be pressed")
    t.do("press esc")
    t.mac("ax", t.process.pid, "Q: " + TEXTS[5])
    until(lambda: t.copied["text"] == TEXTS[5], "a key can’t be pressed")


def all_keys(tree):
    return all(re.search(rf"AXButton “{k}: ", tree) for k in KEYS)


@test("panel", "Quit ends it")
def quits(t):
    t.fresh()
    t.do("press cmd+comma", "click Quit Tuck")
    fine(t.process.wait(30) == 0, f"it ended with {t.process.returncode}")


# ———————————————————————————————————————— Real presses, in one copy that starts itself over again and again

@test("keys", "the shortcut opens the panel and closes it, also after Tuck started itself over", unlocked=True)
@alone
def shortcut(t):
    is_open = lambda: t.window().get("open") is True and t.mac("windows", t.process.pid) != ""
    for _ in range(2):
        until(lambda: t.window().get("waiting"), "it doesn’t start itself over")
        t.press(F14, is_open)
        t.press(F14, lambda: not t.window().get("open", True))
    until(lambda: t.window().get("waiting"), "it doesn’t start itself over")


@test("keys", "a key pressed 40 to 250 ms after the shortcut copies, before there is a window", unlocked=True)
@alone
def quick(t):
    t.fresh()
    t("close")
    came = []
    for gap in (40, 70, 100, 150, 250) * 2:
        until(lambda: t.window().get("waiting"), "it doesn’t start itself over")
        t.mac("board", t.board, "nothing yet")
        for _ in range(8):
            if t.mac("quick", gap, 21) == "1":
                break
        end = time.time() + 2
        while t.copied["text"] != TEXTS[3] and time.time() < end:
            time.sleep(.01)
        came.append((gap, t.copied["text"] == TEXTS[3]))
        t.closes() if came[-1][1] else t("close")
    t.note(f"quick keys: {came}")
    fine(sum(so for _, so in came) >= 9, f"fewer than 9 of 10 quick keys copied: {came}")


@test("keys", "it is small again a while after closing, in the same process, and never takes itself for a second copy")
def small(t):
    t.fresh()
    t.do("press shift+q", "type  unfinished", "close")
    open_kb = int(t.mac("use", t.process.pid).split()[0])
    time.sleep(.5)  # Five times as long as it waits before it starts itself over.
    now = t.window()
    fine(now.get("waiting") is not True, "it started over and lost words that weren’t saved")
    fine(t.do("open")["draft"].endswith("unfinished"), "the words are gone")
    # Its very first start, for the setting that gives memory back, comes before there is a lock.
    starts = lambda: [line for line in open(t.env["OVER"]).read().splitlines() if line.startswith("-rest ")]
    before = len(starts())
    t.do("press esc", "press esc")
    until(lambda: t.window().get("waiting"), "it doesn’t start itself over")
    # It rests at 3.8 to 4.1 MB, and at 5.2 to 5.7 when freed memory stays with it. About 2.4 MB of both is macOS's list of all apps.
    use = lambda: int(t.mac("use", t.process.pid).split()[0])
    until(lambda: use() < min(4700, open_kb - 4096), f"it isn’t small: {use()} KB, after {open_kb} KB")
    t.note(f"memory: {open_kb} KB, then {use()} KB")
    fine(len(starts()) == before + 1 and set(starts()) == {"-rest free"}, f"it kept its lock while it started over: {starts()}")


@test("keys", "another shortcut works at once, and keys that are taken are refused", unlocked=True)
@alone
def another(t):
    t.fresh()
    t.do("press cmd+comma")
    t.shows("⌃⌥⇧⌘F14", "Works in every app")
    t.do("click Change", "press ctrl+alt+shift+cmd+f13")
    t.shows("⌃⌥⇧⌘F13")
    is_open = lambda: t.window().get("open") is True
    t("close")
    t.press(F13, is_open)
    t.do("press cmd+comma", "click Change", "press ctrl+f7")
    t.shows("⌃F7 is used by another app, so ⌃⌥⇧⌘F13 stays.")
    holder = subprocess.Popen([MADE + "/mac", "hold", *F14], stdout=subprocess.PIPE)
    try:
        holder.stdout.readline()
        t.do("click Change", "press ctrl+alt+shift+cmd+f14")
        t.shows("⌃⌥⇧⌘F14 is used by another app, so ⌃⌥⇧⌘F13 stays.")
        t.settings(F14)
        t("close")
        t("open")
        t.shows("⌃⌥⇧⌘F14 belongs to another app. Choose another shortcut in Settings.")
    finally:
        holder.kill()
        holder.wait()
    t.settings(F13)
    t("close")
    t.press(F13, is_open)


@test("keys", "the panel is drawn, dark")
def dark(t):
    looks(t, DARK)


@test("keys", "quit ends it while it waits")
def quits_waiting(t):
    t("close")
    until(lambda: t.window().get("waiting"), "it doesn’t start itself over")
    fine(t("quit")["ok"] and t.process.wait(30) == 0, f"it ended with {t.process.returncode}")


# ———————————————————————————————————————— The command line, and starts that go wrong

@test("shell", "every command works from a shell, without the app")
def commands(t):
    open(t.old, "w").write(json.dumps([{"text": x} for x in TEXTS]))
    ask = lambda *words, **more: (lambda code, said: (code, json.loads(said)))(*t.run(*words, **more))
    code, said = ask("read", "1")
    fine(code == 0 and said["text"] == TEXTS[0], f"before the first start it reads {said}")
    code, said = ask("state")
    fine(code == 0 and said["keys"] == dict(zip(KEYS, TEXTS)) and said["running"] is False and said["folder"] == t.home, f"state says {said}")
    fine(ask("put", "Z", "-", input="from\nthe input\n") == (0, {"ok": True}) and t.file("Z") == "from\nthe input", f"Z has {t.file('Z')!r}")
    fine(ask("copy", "z") == (0, {"ok": True}), "copying says that it failed")
    got = t.copy()
    fine(got["text"] == "from\nthe input" and got["types"][:1] == [PRIVATE], f"copied is {got}")
    code, said = ask("put", "B", "-", input=b"caf\xe9", raw=True)
    fine(code == 1 and said["error"] == "unreadable" and t.file("B") is None, f"bytes that aren’t text: {said}")
    code, said = ask("put", "B", "-", input="x" * 1_000_001)
    fine(code == 1 and said["error"] == "long" and t.file("B") is None, f"over 1 MB: {said}")
    code, said = ask("window")
    fine(code == 1 and said["error"] == "closed", f"without the app: {said}")
    code, said = t.run("help")
    fine(code == 0 and "tuck right-click Q" in said, f"help says {said}")
    code, said = ask("settings", "shortcut", "ctrl+alt+shift+cmd+f16")
    fine(code == 0 and said["settings"]["shortcut"] == "⌃⌥⇧⌘F16", f"settings say {said}")


@test("shell", "a key shows the letter that is printed on it")
def letters(t):
    for layout, want in (("French", {"Q": "A", "W": "Z", "A": "Q", "Z": "W", "1": "1", "5": "5"}), ("German", {"Z": "Y", "Q": "Q"}), ("Dvorak", {"Q": "'", "W": ",", "S": "O"}), ("Turkish", {"R": "I", "S": "İ"}), ("US", {k: k for k in KEYS})):
        t.env["TUCK_LAYOUT"] = "com.apple.keylayout." + layout
        said = json.loads(t.run("state")[1])
        fine(all(said["letters"][k] == v for k, v in want.items()), f"{layout}: {said['letters']}")
    t.env.pop("TUCK_LAYOUT")


@test("shell", "a command says when Tuck runs but doesn’t answer")
def silent(t):
    t.env["TUCK_HEARING"] = "1"
    t.start("-rest")
    fine(json.loads(t.run("state")[1])["running"] is True, "state doesn’t see it")
    os.kill(t.process.pid, signal.SIGSTOP)
    try:
        code, said = t.run("window")
    finally:
        os.kill(t.process.pid, signal.SIGCONT)
    fine(code == 1 and json.loads(said)["error"] == "silent", f"it says {said}")
    t.end()


@test("shell", "closed, Tuck takes no key but its shortcut", unlocked=True)
@alone
def lets_go(t):
    t.run("settings", "shortcut", "ctrl+alt+shift+cmd+f15")
    t.start("-rest")
    t.press(F15, lambda: t("window")["open"])
    t.press(F15, lambda: not t("window")["open"])

    def gone():
        went = t.mac("focus", "5")  # ⌃⌥⇧⌘G, which does nothing in the app in front.
        fine(t("window")["screen"] == "keys", "Tuck took G, though it is closed")
        return went != "0"
    until(gone, "G reaches nobody")
    t.end()


@test("shell", "a disk that is really full costs nothing, and Tuck still starts", unlocked=True)
def full(t):
    image, at = t.home + ".dmg", t.home + "-disk"
    was = t.home
    made = sh("hdiutil", "create", "-size", "2m", "-fs", "HFS+", "-volname", "tuckfull", image)
    fine(made.returncode == 0 and sh("hdiutil", "attach", image, "-nobrowse", "-noverify", "-noautofsck", "-mountpoint", at).returncode == 0, f"no small disk: {made.stderr}")
    try:
        t.home = t.env["TUCK_TEST"] = at + "/t"
        t.run("settings", "shortcut", "ctrl+alt+shift+cmd+f15")
        t.run("put", "Q", "safe")
        t.run("copy", "Q")
        filler = os.open(at + "/filler", os.O_WRONLY | os.O_CREAT)
        for size in (65536, 4096, 512):
            try:
                while os.write(filler, b"x" * size):
                    pass
            except OSError:
                pass
        os.close(filler)
        code, said = t.run("put", "Q", "y" * 9000)
        fine(code == 1 and json.loads(said)["error"] == "full" and t.file("Q") == "safe", f"it says {said}, and Q has {t.file('Q')[:20]!r}")
        t.process = subprocess.Popen([t.exe, "-rest"], env=t.env, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=t.diary)
        t.mac("board", t.board, "nothing yet")
        for _ in range(100):  # It has no room for its socket, so only the shortcut can tell that it is there.
            fine(t.process.poll() is None, f"it ended with {t.process.returncode}")
            if t.mac("post", "113", "9e0000", 1, "count") and t.mac("windows", t.process.pid):
                break
        else:
            raise Failed("it doesn’t open")
        t.end()
        os.remove(at + "/filler")
        fine(t.run("put", "Q", "y" * 9000)[0] == 0 and t.file("Q") == "y" * 9000, "with room again it isn’t saved")
    finally:
        t.end()
        t.home = t.env["TUCK_TEST"] = was
        sh("hdiutil", "detach", at, "-force")


# ———————————————————————————————————————— In front of other apps. Only with a yes from the person at this Mac.

def shot(t, name):
    """Takes only Tuck's own window, never what is behind it."""
    number = t.mac("windows", t.process.pid).splitlines()[0].split()[5]
    fine(sh("screencapture", "-x", "-o", f"-l{number}", f"{t.seen}/{name}.png").returncode == 0, "no picture")


@test("screen", "the keyboard goes to the panel and back, and the app in front stays in front", unlocked=True)
def in_front(t):
    ask = lambda word: sh(MADE + "/mac", word).stdout.strip()  # A helper that stays doesn't learn that another app came to the front.
    front, typist, shown = ask("front"), ask("focus"), lambda: t.mac("windows", t.process.pid) != ""
    t.press(F14, shown)
    until(lambda: ask("focus") == str(t.process.pid), "the panel doesn’t get the keyboard")
    fine(ask("front") == front, "the app in front changed")
    shot(t, "in-front")
    # macOS used to take the keyboard away again within half a second of the first opening, and the panel then closed itself.
    time.sleep(.8)
    fine(shown() and ask("focus") == str(t.process.pid), "a moment later it has lost the keyboard")
    t.mac("post", "12", "0", 1)  # A plain key, only while the panel has the keyboard, so it can't end up in another app.
    until(lambda: t.copied["text"] == TEXTS[5], "a real Q doesn’t copy")
    fine(ask("focus") == typist, "the keyboard isn’t back while the key is still lit")
    until(lambda: not shown(), "the panel stays")
    fine(ask("front") == front, "the app in front changed")
    t.press(F14, shown)
    t.press(F14, lambda: not shown())
    fine(ask("focus") == typist, "the keyboard isn’t back")


@test("screen", "the pocket in the menu bar opens the panel and closes it", unlocked=True)
def pocket(t):
    bar = lambda: "“Tuck”" in t.mac("ax", t.process.pid)
    t.run("settings", "pocket", "on")
    until(bar, "it isn’t in the menu bar")
    t.mac("ax", t.process.pid, "Tuck", "bar")
    until(lambda: t.mac("windows", t.process.pid), "it doesn’t open the panel")
    shot(t, "pocket")
    t.mac("ax", t.process.pid, "Tuck", "bar")
    until(lambda: not t.window()["open"], "it doesn’t close the panel")
    t.run("settings", "pocket", "off")
    until(lambda: not bar(), "it stays in the menu bar")


# ————————————————————————————————————————

def main():
    words = sys.argv[1:]

    def option(name, usual):
        if name not in words:
            return usual
        at = words.index(name)
        words.pop(at)
        return words.pop(at)
    global PATIENCE
    app, patience = os.path.abspath(option("--app", REPO + "/build/Tuck 2.app")), float(option("--wait", 0)) * 3600
    screen, tries, first = "--screen" in words, "--try" in words, "--first" in words
    if first:
        PATIENCE = 6
    seen = os.path.abspath(option("--seen", MADE + "/seen" + ("-front" if screen else "")))
    words = " ".join(w for w in words if w not in ("--screen", "--try", "--first"))
    tools()
    shutil.rmtree(seen, ignore_errors=True)
    os.makedirs(seen)
    box, results, said = tempfile.mkdtemp(prefix="tuck"), [], threading.Lock()
    held = open(tempfile.gettempdir() + "/tuck-verify-keys", "w")
    fcntl.flock(held, fcntl.LOCK_EX)  # The shortcuts belong to the whole Mac, so only one run at a time presses them.

    def lane(name):
        mac = Mac()
        try:
            wanted = [one for one in LANES[name] if words in one[0]]
            if not wanted:
                return
            if name == "panel":
                t = Tuck(box, name, app, seen, mac, TUCK_LOOK="light")
                t.start()
            elif name == "keys":
                open(box + "/over", "w").close()
                t = Tuck(box, name, app, seen, mac, F14, TUCK_LOOK="dark", TUCK_PATIENCE=".1", DYLD_INSERT_LIBRARIES=MADE + "/over", OVER=box + "/over")
                os.makedirs(t.home + "/keys", 0o700)
                open(t.home + "/settings.json", "w").write(json.dumps({"pocket": False, "shortcut": {"code": int(F14[0]), "held": 6912}}))
                t.start()
            elif name == "screen":
                t = Tuck(box, name, app, seen, mac, F14, TUCK_SHOW="1")
                os.makedirs(t.home + "/keys", 0o700)
                for key, text in zip(KEYS, TEXTS):
                    open(t.path(key), "w").write(text)
                open(t.home + "/settings.json", "w").write(json.dumps({"pocket": False, "shortcut": {"code": int(F14[0]), "held": 6912}}))
                t.start()
            else:
                t = Tuck(box, name, app, seen, mac)
            for what, work, unlocked in wanted:
                if enough.is_set():
                    return
                began, why = time.time(), None
                try:
                    if unlocked and mac.locked:
                        why = "not now: the screen is locked"
                    else:
                        work(t)
                except Exception as error:
                    why = f"{type(error).__name__}: {error}" if not isinstance(error, Failed) else str(error)
                    t.note(f"NO: {why}")
                if why and enough.is_set():
                    return
                if why and first and not why.startswith("not now"):
                    enough.set()
                with said:
                    results.append(why)
                    print(f"{'NO ' if why else 'ok '} {what} ({(time.time() - began) * 1000:.0f} ms){': ' + why if why else ''}", flush=True)
        finally:
            mac.process.kill()

    try:
        if tries:
            t = Tuck(box, "try", app, seen, Mac(), **({"TUCK_LAYOUT": os.environ["TUCK_LAYOUT"]} if "TUCK_LAYOUT" in os.environ else {}))
            open(t.old, "w").write(json.dumps([{"text": x} for x in TEXTS]))
            t.start()
            input(f"export TUCK_TEST='{t.home}' TUCK_CLIPBOARD={t.board}\n'{t.exe}' open\nReturn ends it. ")
            return 0
        if screen:
            end = time.time() + patience
            while sh(MADE + "/mac", "locked").stdout.split()[0] == "1" or int(sh(MADE + "/mac", "locked").stdout.split()[1]) < 120:
                if time.time() > end:
                    print("The screen is locked or someone is at the Mac, so nothing is shown now.")
                    return 3
                time.sleep(5)
        began = time.time()
        lanes = [threading.Thread(target=lane, args=[name]) for name in (["screen"] if screen else ["panel", "keys", "shell"])]
        for one in lanes:
            one.start()
        for one in lanes:
            one.join()
        good = sum(why is None for why in results)
        print(f"{good} of {len(results)} hold, in {time.time() - began:.1f} s. Pictures and all answers: {seen}")
        return 0 if results and good == len(results) else 3 if all(why is None or why.startswith("not now") for why in results) else 1
    finally:
        for t in Tuck.all:
            t.end()
        shutil.rmtree(box, ignore_errors=True)


if __name__ == "__main__":
    sys.exit(main())
