#!/usr/bin/env python3
"""Ends, pauses and starves the real program at every step of every change, and checks what is left.

  steps.py [--app PATH] [--out FILE]     the build
  steps.py --broken                      three copies with a guard taken out, which must fail

After each try a fresh Tuck must show the texts from before the change or from after it, whole and on their keys. Undo
must bring back the ones from before, and the same change must still work.
"""
import concurrent.futures, itertools, json, os, re, shutil, signal, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(os.path.dirname(HERE)))
A, B, C = "first text\nwith a second line", "שלום 👩‍👩‍👧 " * 900, "third"
EARLIER = "put here last"
CHANGES = {
    "a new text": ("put", "G", C), "another text": ("put", "Q", C), "delete": ("delete", "Q"), "move": ("move", "Q", "G"), "swap": ("move", "Q", "W"),
}


def after(change, keys):
    keys, (what, key, *more) = dict(keys), change
    if what == "put":
        keys[key] = more[0]
    elif what == "delete":
        del keys[key]
    else:
        here, there = keys.pop(key), keys.pop(more[0], None)
        keys[more[0]] = here
        if there:
            keys[key] = there
    return keys


class Bench:
    def __init__(self, exe):
        self.exe, self.box, self.number, self.wrong, self.tries = exe, os.path.realpath(tempfile.mkdtemp(prefix="tuck-steps")), itertools.count(), [], 0
        self.lib = self.box + "/step.dylib"
        subprocess.run(["clang", "-O", "-dynamiclib", HERE + "/step.c", "-o", self.lib], check=True)

    def folder(self, like=None):
        home = f"{self.box}/{next(self.number)}"
        if like:
            shutil.copytree(like, home, copy_function=shutil.copy2)
        return home

    def start(self, home, *words, at=None, do=None, log=None, old=None):
        env = {k: v for k, v in os.environ.items() if not k.startswith(("TUCK_", "STEP_"))}
        env |= {"TUCK_TEST": home, "TUCK_CLIPBOARD": "tuck-steps"}
        if old:
            env["TUCK_OLD"] = old
        if at or log:
            env |= {"DYLD_INSERT_LIBRARIES": self.lib, "STEP_HOME": home, **({"STEP_AT": str(at), "STEP_DO": do} if at else {}), **({"STEP_LOG": log} if log else {})}
        return subprocess.Popen([self.exe, *words], env=env, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True)

    def run(self, home, *words, **more):
        process = self.start(home, *words, **more)
        try:
            said = process.communicate(timeout=30)[0]
        except subprocess.TimeoutExpired:
            process.kill()
            return {"ok": False, "error": "hangs"}
        return json.loads(said) if said.strip() else {"ok": False, "error": "died"}

    def keys(self, home, old=None):
        return self.run(home, "state", old=old).get("keys")

    def steps(self, like, change, old=None):
        home, log = self.folder(like), f"{self.box}/{next(self.number)}.log"
        said = self.run(home, *change, log=log, old=old)
        assert said["ok"], (change, said)
        return [line.split(" ", 1)[1].strip() for line in open(log)]

    def expect(self, fine, what):
        self.tries += 1
        if not fine:
            self.wrong.append(what)

    def each(self, work, tries):
        with concurrent.futures.ThreadPoolExecutor(10) as pool:
            list(pool.map(lambda t: work(*t), tries))


def one_copy(b, like, before, name, change, now, undone, line):
    """`line` is what the keys held from the first change to the last, also when `change` is an undo."""
    steps = b.steps(like, change)

    def attempt(at, how):
        where, home = f"{name}, {how} at step {at} ({steps[at - 1]})", b.folder(like)
        said = b.run(home, *change, at=at, do=how)
        found = b.keys(home)
        b.expect(found in (before, now), f"{where}: the keys hold {short(found)}")
        if how == "full":
            b.expect(found == (now if said["ok"] else before), f"{where}: it said {said}, but the keys hold {short(found)}")
        else:
            b.expect(said.get("error") == "died", f"{where}: it wasn't ended")
        there = b.folder(home)
        walked = []
        for word in ("undo", "redo"):
            while b.run(there, word)["ok"] and len(walked) < 20:
                walked.append(b.keys(there))
        # A change that was ended before it happened, and one that was made and not marked, must not make a mix of their neighbours.
        b.expect(all(k in line for k in walked) and {} in walked and walked[-1] in line[-2:], f"{where}: undo and redo went through {[short(k) for k in walked]}")
        shutil.rmtree(there, ignore_errors=True)
        if found == before:
            again = b.run(home, *change)
            b.expect(again["ok"] and b.keys(home) == now, f"{where}: a second try gave {again} and {short(b.keys(home))}")
        back = b.run(home, "redo" if change[0] == "undo" else "undo")
        b.expect(back["ok"] and b.keys(home) == undone, f"{where}: taking it back gave {back} and {short(b.keys(home))}")
        shutil.rmtree(home, ignore_errors=True)
    b.each(attempt, [(at, how) for at in range(1, len(steps) + 1) for how in ("kill", "full") + (("half",) if steps[at - 1].startswith("write") else ())])
    return steps


def two_copies(b, like, before, name, change, other):
    steps = b.steps(like, change)

    def attempt(at):
        where, home = f"{name}, paused at step {at} ({steps[at - 1]}) while another does {other[:2]}", b.folder(like)
        slow = b.start(home, *change, at=at, do="stop")
        os.waitpid(slow.pid, os.WUNTRACED)
        quick = b.run(home, *other)
        os.kill(slow.pid, signal.SIGCONT)
        said = json.loads(slow.communicate(timeout=30)[0])
        done, found = [c for c, answer in ((change, said), (other, quick)) if answer["ok"]], b.keys(home)
        allowed = []
        for order in itertools.permutations(done):
            keys = before
            try:
                for c in order:
                    keys = after(c, keys)
                allowed.append(keys)
            except KeyError:
                pass
        b.expect(found in allowed, f"{where}: they said {said}, {quick}, and the keys hold {short(found)}")
        for _ in done:
            b.run(home, "undo")
        b.expect(b.keys(home) == before, f"{where}: they said {said}, {quick}; taking back {len(done)} gave {short(b.keys(home))}")
        shutil.rmtree(home, ignore_errors=True)
    b.each(attempt, [(at,) for at in range(1, len(steps) + 1)])


def after_an_undo(b, like, before):
    """A change that fails or is ended must leave alone what can be made again. One that was made ends it."""
    start = b.folder(like)
    b.run(start, "put", "E", "taken back"); b.run(start, "undo")
    change, now = CHANGES["a new text"], after(CHANGES["a new text"], before)
    steps = b.steps(start, change)

    def attempt(at, how):
        where, home = f"a new text after an undo, {how} at step {at} ({steps[at - 1]})", b.folder(start)
        b.run(home, *change, at=at, do=how)
        found, again = b.keys(home), b.run(home, "redo")
        want = {**before, "E": "taken back"} if found == before else now
        b.expect(found in (before, now) and again["ok"] == (found == before) and b.keys(home) == want, f"{where}: {short(found)}, then redo gave {again} and {short(b.keys(home))}")
        b.expect(not b.run(home, "redo")["ok"], f"{where}: there was more to redo")
        shutil.rmtree(home, ignore_errors=True)
    b.each(attempt, [(at, how) for at in range(1, len(steps) + 1) for how in ("kill", "full") + (("half",) if steps[at - 1].startswith("write") else ())])
    return steps


def arriving(b):
    """The old Tuck's file. Until its texts are on the keys, nothing says that they are."""
    old = b.box + "/entries.json"
    texts = [A, B.strip(), C, "4", "5", "6"]
    json.dump([{"id": str(i), "text": t} for i, t in enumerate(texts)], open(old, "w"))
    whole, want = open(old, "rb").read(), dict(zip("12345Q", texts))
    steps = b.steps(None, ("state",), old=old)

    def attempt(at, how):
        where, home = f"the old texts, {how} at step {at} ({steps[at - 1]})", b.folder()
        b.run(home, "state", at=at, do=how, old=old)
        b.expect(b.keys(home, old=old) == want, f"{where}: the next start shows {short(b.keys(home, old=old))}")
        b.expect(open(old, "rb").read() == whole, f"{where}: the old file changed")
        shutil.rmtree(home, ignore_errors=True)
    b.each(attempt, [(at, how) for at in range(1, len(steps) + 1) for how in ("kill", "full") + (("half",) if steps[at - 1].startswith("write") else ())])
    return steps


def short(keys):
    return {k: v[:14] for k, v in keys.items()} if keys else keys


def check(exe):
    b = Bench(exe)
    try:
        like = b.folder()
        for change in (("put", "Q", A), ("put", "W", B), ("put", "Z", EARLIER)):
            assert b.run(like, *change)["ok"]
        before = {"Q": A, "W": B.strip(), "Z": EARLIER}
        assert b.keys(like) == before, b.keys(like)
        counts = {"the old texts": len(arriving(b))}
        start = [{}, {"Q": A}, {"Q": A, "W": B.strip()}, before]
        for name, change in CHANGES.items():
            counts[name] = len(one_copy(b, like, before, name, change, after(change, before), before, start + [after(change, before)]))
        counts["a new text after an undo"] = len(after_an_undo(b, like, before))
        changed = b.folder(like)
        b.run(changed, *CHANGES["swap"])
        counts["undo"] = len(one_copy(b, changed, after(CHANGES["swap"], before), "undo", ("undo",), before, after(CHANGES["swap"], before), start + [after(CHANGES["swap"], before)]))
        b.run(changed, "undo")
        counts["redo"] = len(one_copy(b, changed, before, "redo", ("redo",), after(CHANGES["swap"], before), before, start + [after(CHANGES["swap"], before)]))
        for one, other in (("another text", ("put", "Q", "theirs")), ("delete", ("put", "Q", "theirs")), ("move", ("put", "G", "theirs")), ("swap", ("delete", "W")), ("a new text", ("move", "Q", "G"))):
            two_copies(b, like, before, one, CHANGES[one], other)
        return b, counts
    finally:
        shutil.rmtree(b.box, ignore_errors=True)


BROKEN = {
    "writes over a text in place": ("Store.swift", "done = renamex_np(temporary, paths[0], change.before[0] == nil ? UInt32(RENAME_EXCL) : 0)", "unlink(temporary); unlink(paths[0]); try Files.write(text, to: paths[0]); done = 0"),
    "doesn’t find out whether a killed change happened": ("Store.swift", "let happened = (try? holds(record.before, on: record.keys)) != true", "let happened = true"),
    "has no lock": ("Store.swift", "while flock(lock, LOCK_EX | LOCK_NB) != 0 {", "while flock(lock, LOCK_EX | LOCK_NB) == 7 {"),
}


def broken(name):
    file, good, bad = BROKEN[name]
    box = tempfile.mkdtemp(prefix="tuck-broken")
    try:
        shutil.copytree(REPO + "/Sources", box + "/Sources")
        path = f"{box}/Sources/Core/{file}"
        text = open(path).read()
        assert text.count(good) == 1, name
        open(path, "w").write(text.replace(good, bad))
        every = [os.path.join(at, f) for at, _, files in os.walk(box + "/Sources") for f in files]
        made = subprocess.run(["nice", "-n", "10", "swiftc", "-Onone", "-swift-version", "5", "-target", "arm64-apple-macos26.0", "-module-name", "Tuck", "-module-cache-path", REPO + "/build/made/cache", *every, "-o", box + "/tuck"], capture_output=True, text=True)
        assert made.returncode == 0, made.stderr[-600:]
        return check(box + "/tuck")[0]
    finally:
        shutil.rmtree(box, ignore_errors=True)


if __name__ == "__main__":
    words = sys.argv[1:]
    if "--broken" in words:
        fine = True
        for name, found in zip(BROKEN, concurrent.futures.ThreadPoolExecutor(3).map(broken, BROKEN)):
            fine = fine and bool(found.wrong)
            print("ok  " if found.wrong else "NO  ", f"a copy that {name}: {len(found.wrong)} of {found.tries} checks fail, such as\n      " + "\n      ".join(found.wrong[:2]))
        sys.exit(not fine)
    exe = (words[words.index("--app") + 1] if "--app" in words else REPO + "/build/Tuck 2.app") + "/Contents/MacOS/tuck"
    b, counts = check(exe)
    lines = [f"{'ok ' if not b.wrong else 'NO '} {b.tries - len(b.wrong)} of {b.tries} checks hold. Steps in each change: {counts}"] + b.wrong[:20]
    print("\n".join(lines))
    if "--out" in words:
        open(words[words.index("--out") + 1], "w").write("\n".join(lines) + "\n")
    sys.exit(bool(b.wrong))
