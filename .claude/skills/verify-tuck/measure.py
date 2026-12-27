#!/usr/bin/env python3
"""Measures the old Tuck and the new one in turn, in the same way, on the same 14 made-up texts. About nine minutes, nearly all of it waiting: never more than three copies run at once.

  measure.py OLD.app [--app PATH] [--out FILE]     OLD.app is built from commit f66ed9a

While the screen is locked it measures only size, waiting and starting, as the shortcut is pressed for real. Both have folders and clipboards of their own. The old one can't open its panel out of sight, so ask the person at this Mac first.
"""
import fcntl, json, os, statistics, subprocess, sys, tempfile, shutil, threading, time

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(os.path.dirname(HERE)))
sys.path.insert(0, REPO + "/Tests/App")
sys.dont_write_bytecode = True
from run import TEXTS

words = sys.argv[1:]
option = lambda name, usual: words[words.index(name) + 1] if name in words else usual
APPS = {"old": os.path.abspath(words[0]), "new": os.path.abspath(option("--app", REPO + "/build/Tuck 2.app"))}
EXE = {"old": APPS["old"] + "/Contents/MacOS/Tuck", "new": APPS["new"] + "/Contents/MacOS/tuck"}
box = tempfile.mkdtemp(prefix="tuck-measure")
running, failed, number = [], [], iter(range(10**6))


def tool(*w):
    said = subprocess.run([box + "/tools", *map(str, w)], capture_output=True, text=True)
    if said.returncode:
        failed.append(" ".join(map(str, w)))
    return said.stdout.split()


class App:
    def __init__(self, side, *more, probe=None, patience=50):  # Instead of five minutes. The first restart comes after a fifth of it.
        self.side, home = side, f"{box}/{next(number)}"
        os.mkdir(home)
        entries = json.dumps([{"id": f"00000000-0000-0000-0000-{i:012}", "text": t} for i, t in enumerate(TEXTS)])
        open(home + ("/entries.json" if side == "old" else "/old.json"), "w").write(entries)
        self.home, self.out, self.board = home, home + ".out", "tuck-demo" if side == "old" else f"tuck-measure-{os.path.basename(home)}"
        self.env = {**os.environ, "PROBE": self.out, "READY": self.out, "PROBE_NAME": os.path.basename(home)}
        self.env.pop("MallocSpaceEfficient", None)  # The new one sets it and starts itself over, which belongs to its start time.
        if side == "old":
            self.env["TUCK_DEMO_DIR"] = home
        else:
            self.env |= {"TUCK_TEST": home + "/t", "TUCK_OLD": home + "/old.json", "TUCK_CLIPBOARD": self.board, "TUCK_PATIENCE": str(patience)}
            self.ask("settings", "shortcut", "ctrl+alt+shift+cmd+f14" if probe or more else "ctrl+alt+shift+cmd+f16")
        env = {**self.env, **({"DYLD_INSERT_LIBRARIES": f"{box}/{probe}"} if probe else {})}
        self.process = subprocess.Popen([EXE[side], *more], env=env, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        self.pid, _ = self.process.pid, running.append(self)

    def ask(self, *w):
        return json.loads(subprocess.run([EXE["new"], *w], env=self.env, capture_output=True, text=True).stdout or "{}")

    def said(self, word=None):
        for _ in range(500):
            rows = [line.split() for line in open(self.out)] if os.path.exists(self.out) else []
            rows = [r for r in rows if r and (word is None or r[0] == word)]
            if rows:
                return float(rows[-1][-1])
            time.sleep(.01)
        failed.append(f"{self.side} never said {word}")
        return float("nan")

    def tell(self, tool_word, of, what):
        open(self.out, "w").close()
        came = tool(tool_word, of, f"tuck.{os.path.basename(self.home)}.{what}", 2)
        return float(came[0]) - self.said(what) if came else None

    def use(self):
        kb, ms, wakes, interrupts = tool("use", self.pid)
        return int(kb), float(ms), int(wakes), int(interrupts)

    def end(self):
        self.process.kill()
        self.process.wait()


def starts(result):
    for _ in range(11):
        for side in APPS:
            app = App(side, probe="ready.dylib")
            result[side]["start until ready, ms"].append(app.said() - float(tool("born", app.pid)[0]))
            app.end()


def presses(result):
    pair = {}
    for side in APPS:
        pair[side] = App(side, probe="probe.dylib")
    time.sleep(1.5)
    for word in ("open", "close"):
        pair["new"].ask(word)
    for _ in range(25):
        for side, app in pair.items():
            result[side]["pressing the pocket until the panel is on the screen, ms"].append(app.tell("flip", app.pid, "open"))
            time.sleep(.1)
            result[side]["a key until the text is on the clipboard, ms"].append(app.tell("changed", app.board, "copy"))
            time.sleep(.35)
    board = json.loads(subprocess.run([box + "/tools", "board", pair["new"].board], capture_output=True, text=True).stdout)
    if board["text"] != TEXTS[3]:
        failed.append("the new one copied something else")
    for side, app in pair.items():
        app.tell("flip", app.pid, "open")
        time.sleep(1)
        result[side]["memory with the panel open for the 26th time, KB"].append(app.use()[0])
    pair["new"].ask("close")
    pair["old"].end()
    for _ in range(25):
        came = tool("press", pair["new"].pid, 107, "9e0000", 2)
        result["new"]["the shortcut until the panel is on the screen, ms"].append(float(came[1]) - float(came[0]) if came else None)
        time.sleep(.1)
        pair["new"].ask("close")
    pair["new"].end()
    for _ in range(10):
        app = App("new", "-rest")
        time.sleep(.5)
        came = tool("press", app.pid, 107, "9e0000", 2)
        result["new"]["the shortcut until the panel is on the screen, after a long rest, ms"].append(float(came[1]) - float(came[0]) if came else None)
        app.end()


def rests(result, side):
    app = App(side)
    time.sleep(20)
    a = app.use()
    time.sleep(60)
    b = app.use()
    result[side]["memory while waiting, KB"].append(b[0])
    result[side]["processor time in 60 s of waiting, ms"].append(b[1] - a[1])
    result[side]["wake-ups in 60 s of waiting"].append(b[2] - a[2] + b[3] - a[3])
    app.end()


def one_use(result):
    """The memory from waiting to waiting again, with a text changed on the way."""
    app, name = App("new"), "memory during one use, KB: "
    steps = [("waiting", [], 20), ("the panel is open", ["open"], 1.5), ("a text is being changed", ["press", "shift+q"], 1.5), ("closed again", ["close"], 2.5), ("a while later", [], 57)]
    for step, words_, pause in steps:
        if step == "closed again":
            app.ask("press", "esc")
        if words_:
            app.ask(*words_)
        if step == "a text is being changed":
            app.ask("type", " and some more words")
        time.sleep(pause)
        result["new"][name + step].append(app.use()[0])
    app.end()


def main():
    for source, kind, name in ((REPO + "/Tests/App/mac.m", [], "tools"), (HERE + "/probe.m", ["-dynamiclib"], "probe.dylib"), (HERE + "/ready.c", ["-dynamiclib"], "ready.dylib")):
        subprocess.run(["clang", "-O", *(["-fobjc-arc"] if source.endswith("m") else []), "-w", *kind, source, *(["-framework", "AppKit", "-framework", "Carbon"] if source.endswith("m") else ["-framework", "CoreFoundation"]), "-o", f"{box}/{name}"], check=True)
    locked = tool("locked")[0] == "1"
    from collections import defaultdict
    result, load = {"old": defaultdict(list), "new": defaultdict(list)}, [os.getloadavg()[0]]
    try:
        for side, app in APPS.items():
            result[side]["size, bytes"].append(sum(os.path.getsize(os.path.join(at, f)) for at, _, files in os.walk(app) for f in files))
        waiting = [threading.Thread(target=rests, args=(result, side)) for _ in range(6) for side in APPS]
        waiting += [threading.Thread(target=one_use, args=(result,)) for _ in range(3)]
        for three in range(0, len(waiting), 3):
            [t.start() for t in waiting[three:three + 3]]
            [t.join() for t in waiting[three:three + 3]]  # Nothing else meanwhile: macOS tells every app when another one starts.
        starts(result)
        if not locked:
            with open(tempfile.gettempdir() + "/tuck-verify-keys", "w") as held:
                fcntl.flock(held, fcntl.LOCK_EX)  # The shortcuts belong to the whole Mac. The app tests wait here too.
                presses(result)
        load.append(os.getloadavg()[0])
    finally:
        for app in running:
            app.end()
        shutil.rmtree(box, ignore_errors=True)
    lines = [f"load {load[0]:.0f} to {load[-1]:.0f} on {os.cpu_count()} cores; {len(failed)} errors {failed[:5]}"]
    for name in dict.fromkeys([*result["old"], *result["new"]]):
        for side in APPS:
            all_ = [x for x in result[side][name] if x is not None]
            if all_:
                lines.append(f"{name:72} {side}  {statistics.median(all_):10.2f}   {min(all_):.2f} to {max(all_):.2f}, n={len(all_)}")
    if locked:
        lines.append("The screen is locked, and macOS shows no windows and sends no shortcuts then, so opening and copying were not measured.")
    print("\n".join(lines))
    if "--out" in words:
        open(option("--out", None), "w").write("\n".join(lines) + "\n")
    return bool(failed)


if __name__ == "__main__":
    sys.exit(main())
