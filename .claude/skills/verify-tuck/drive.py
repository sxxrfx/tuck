#!/usr/bin/env python3
"""Drives hidden copies of Tuck on made-up texts, each in a folder of its own, and keeps what it saw.

  drive.py doctor [--app PATH]             is this build worth driving?
  drive.py list                            every feature, one line each
  drive.py run [FEATURE…] [--app PATH] [--out DIR] [--screen] [--wait HOURS]
  drive.py try                             a copy that stays until Return, to look around by hand

Evidence goes to build/verified/<commit>/<feature>/. Copies and their folders are gone at the end.
--screen puts the panel in front of everything and takes the keyboard. Only with a yes from the person at this Mac.
It needs an unlocked screen and a Mac that nobody has touched for two minutes. --wait starts by itself as soon as that is so.
"""
import concurrent.futures, fcntl, json, os, plistlib, shutil, subprocess, sys, tempfile, time, traceback

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(os.path.dirname(HERE)))
SHORTCUT = ("107", "9e0000")  # ⌃⌥⇧⌘F14. Another project’s checks press F16 to F20 the same way, so stay away from those.


def sh(*words, **more):
    return subprocess.run([str(w) for w in words], capture_output=True, text=True, **more)


class Keys:
    """The shortcut belongs to the whole Mac, so only one copy in one run at a time listens to it."""

    def __enter__(self):
        held = open(tempfile.gettempdir() + "/tuck-verify-keys", "w")
        fcntl.flock(held, fcntl.LOCK_EX)
        self.held = held

    def __exit__(self, *_):
        self.held.close()


class Bench:
    def __init__(self, app, out):
        self.app, self.exe, self.out = app, app + "/Contents/MacOS/tuck", out
        self.box, self.copies = tempfile.mkdtemp(prefix="tuck"), []
        self.keys = Keys()
        self.tools = self.box + "/tools"
        made = sh("clang", "-O", "-fobjc-arc", "-Wno-deprecated-declarations", HERE + "/tools.m", "-framework", "AppKit", "-framework", "Carbon", "-o", self.tools)
        if made.returncode:
            raise SystemExit(made.stderr)

    def tool(self, *words):
        return sh(self.tools, *words).stdout.strip()

    def locked(self):
        return self.tool("locked").split()[0] == "1"

    def idle(self):
        return int(self.tool("locked").split()[1])

    def close(self):
        for copy in self.copies:
            copy.end()
        shutil.rmtree(self.box, ignore_errors=True)


class Copy:
    """One Tuck with a folder and a clipboard of its own, and a diary of all that was done with it."""

    def __init__(self, bench, feature, name="a", old=None, look=None, **env):
        self.bench, self.name, self.process = bench, name, None
        self.dir = f"{bench.out}/{feature}"
        os.makedirs(self.dir, exist_ok=True)
        self.home = f"{bench.box}/{feature}-{name}"
        self.board = f"tuck-verify-{os.getpid()}-{feature}-{name}"
        self.env = {**os.environ, "TUCK_TEST": self.home, "TUCK_CLIPBOARD": self.board, **env}
        if old is not None:
            path = self.home + "-old.json"
            open(path, "w").write(old if isinstance(old, str) else json.dumps([{"id": str(i), "text": t} for i, t in enumerate(old)]))
            self.env["TUCK_OLD"] = path
        if look:
            self.env["TUCK_LOOK"] = look
        bench.copies.append(self)

    def note(self, line):
        with open(self.dir + "/steps.txt", "a") as diary:
            diary.write(line + "\n")

    def __call__(self, *words, input=None, fine=True):
        said = sh(self.bench.exe, *words, env=self.env, input=input, timeout=30)
        self.note(f"$ tuck {' '.join(map(str, words))}\n  {said.stdout.strip()[:6000]}{said.stderr.strip()[:300]}")
        answer = json.loads(said.stdout)
        if fine and not answer["ok"]:
            raise AssertionError(f"tuck {words}: {answer}")
        return answer

    def start(self, *words, keys=False):
        self.end()
        if keys:
            self("settings", "shortcut", "ctrl+alt+shift+cmd+f14")
        self.process = subprocess.Popen([self.bench.exe, *words], env=self.env, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=open(self.dir + "/stderr.txt", "a"))
        self.until("it answers", lambda: self("window", fine=False)["ok"])
        return self

    @property
    def pid(self):
        return self.process.pid

    def end(self):
        if self.process and self.process.poll() is None:
            self.process.kill()
            self.process.wait()

    def check(self, what, fine):
        self.note(f"{'yes' if fine else 'NO'}: {what}")
        if not fine:
            raise AssertionError(what)

    def until(self, what, test, seconds=5):
        end = time.time() + seconds
        while time.time() < end:
            if test():
                return self.note(f"yes: {what}")
            time.sleep(.03)
        self.check(what, False)

    def window(self):
        return self("window")

    def has(self, name):
        return any(name in n for n in self.window()["names"])

    def keys(self):
        return self("state")["keys"]

    def clipboard(self, text=None, private=False):
        if text is not None:
            return self.bench.tool("board", self.board, text, *(["private"] if private else []))
        return json.loads(self.bench.tool("board", self.board) or "{}")

    def picture(self, name):
        self("screenshot", f"{self.dir}/{name}.png")

    def post(self, code=SHORTCUT[0], flags=SHORTCUT[1], done=lambda: False):
        self.note(f"a real key press: code {code}, held {flags}")
        if (code, flags) != SHORTCUT:
            return self.bench.tool("post", code, flags, 1)
        for _ in range(8):
            if self.bench.tool("post", code, flags, 1, "count").split()[1] == "1":
                return
            if done():
                return self.note("only Tuck heard this press")
            self.note("macOS passed this press to nobody, so it is sent again")
        raise AssertionError("macOS passes on no key presses now")

    def seen(self):
        return bool(self.bench.tool("windows", self.pid))

    def path(self, key):
        return f"{self.home}/keys/{key}.txt"

    def file(self, key):
        return open(self.path(key), newline="").read() if os.path.exists(self.path(key)) else None


def newest(folder):
    return max(os.path.getmtime(os.path.join(at, f)) for at, _, files in os.walk(folder) for f in files)


def doctor(bench):
    fine = True

    def line(ok, what):
        nonlocal fine
        fine = fine and ok
        print("ok " if ok else "NO ", what)
    line(os.path.exists(bench.exe), f"there is a build: {bench.app}")
    line(os.path.getmtime(bench.exe) >= newest(REPO + "/Sources"), "it is newer than the sources")
    line(sh("codesign", "--verify", "--strict", bench.app).returncode == 0, "its signature fits")
    about = plistlib.load(open(bench.app + "/Contents/Info.plist", "rb"))
    line(about["CFBundleIdentifier"] != "io.github.sxxrfx.tuck", "it has a name of its own beside an installed Tuck")
    copy = Copy(bench, "doctor").start()
    line(copy.window()["ok"], "a copy starts and answers")
    copy.end()
    print("   the screen is", "locked" if bench.locked() else "open", "and nobody touched the Mac for", bench.idle(), "seconds")
    return fine


def main():
    words = sys.argv[1:]

    def option(name, usual):
        if name in words:
            at = words.index(name)
            words.pop(at)
            return words.pop(at)
        return usual
    app = os.path.abspath(option("--app", REPO + "/build/Tuck 2.app"))
    commit = sh("git", "-C", REPO, "rev-parse", "--short", "HEAD").stdout.strip()
    if sh("git", "-C", REPO, "status", "--porcelain", "Sources", "scripts").stdout.strip():
        commit += "-changed"
    out = os.path.abspath(option("--out", f"{REPO}/build/verified/{commit}"))
    screen, patience = "--screen" in words, float(option("--wait", 0)) * 3600
    words = [w for w in words if w != "--screen"]
    sys.path.insert(0, HERE)
    sys.dont_write_bytecode = True
    import features
    if not words or words[0] == "list":
        for name, (work, needs) in features.ALL.items():
            print(f"{name:26}{work.__doc__.splitlines()[0]}{'  (--screen)' if needs else ''}")
        return 0
    bench = Bench(app, out)
    try:
        if words[0] == "doctor":
            return 0 if doctor(bench) else 1
        if words[0] == "try":
            copy = Copy(bench, "try", old=features.TEXTS).start()
            input(f"export TUCK_TEST='{copy.home}' TUCK_CLIPBOARD={copy.board}\n'{bench.exe}' open\nReturn ends it. ")
            return 0
        if words[0] != "run" or not doctor(bench):
            return 1
        wanted = words[1:] or [n for n, (_, needs) in features.ALL.items() if not needs or screen]
        if screen:
            end = time.time() + patience
            while bench.locked() or bench.idle() < 120:
                if time.time() > end:
                    print("The screen is locked or someone is at the Mac, so nothing is shown now.")
                    return 3
                time.sleep(5)
        results = {}

        def one(name):
            work, needs = features.ALL[name]
            shutil.rmtree(f"{out}/{name}", ignore_errors=True)
            began = time.time()
            try:
                said = work(bench, name)
                results[name] = {"proven": said != "skipped", "seconds": round(time.time() - began, 1)}
                if said == "skipped":
                    results[name]["why"] = "the screen is locked, and macOS sends no shortcuts then"
            except Exception as error:
                results[name] = {"proven": False, "why": f"{error}", "trace": traceback.format_exc().splitlines()[-3:]}
            print("ok " if results[name]["proven"] else "NO ", name, results[name].get("why", ""), flush=True)
        shown = [n for n in wanted if features.ALL[n][1]]
        with concurrent.futures.ThreadPoolExecutor(2) as pool:
            list(pool.map(one, [n for n in wanted if n not in shown]))
        for name in shown:
            one(name)
        before = json.load(open(out + "/result.json")) if os.path.exists(out + "/result.json") else {}
        json.dump({**before, **results}, open(out + "/result.json", "w"), indent=1)
        print(sum(r["proven"] for r in results.values()), "of", len(results), "proven. Evidence:", out)
        return 0 if all(r["proven"] for r in results.values()) else 1
    finally:
        bench.close()


if __name__ == "__main__":
    sys.exit(main())
