---
name: verify-tuck
description: "Drive the real Tuck (a macOS panel of twenty keys that each copy a text, and its command line) and prove what a person can do with it: start hidden copies with their own data, press the shortcut, click, take pictures, check files and clipboards, and measure it beside the old Tuck. Use before saying that a change to Tuck works, after any change under Sources/, and to run or extend the feature map in features/."
---

# Verify Tuck

Tuck waits without a window, opens a panel with a shortcut, and puts a text on the clipboard with one key. The same program is its command line. `drive.py` runs copies of the release build that keep their own texts, stay behind every other window, and never take the keyboard, the pointer or the user's clipboard.

Run everything from the repo's root. `D=.claude/skills/verify-tuck/drive.py`.

## Launch

```
scripts/build.sh      # makes build/Tuck 2.app, under a minute
$D try                # one copy with 14 made-up texts; prints its folder and clipboard, and ends when you press Return
```

A copy is ready when `tuck window` answers. `drive.py` waits for that. To give a waiting copy commands from another shell, export the two variables that `try` prints, then:

```
alias tuck="'$PWD/build/Tuck 2.app/Contents/MacOS/tuck'"
tuck open; tuck press shift+q; tuck type " and more"; tuck press return; tuck screenshot /tmp/tuck.png
```

**Never start the program without both `TUCK_TEST` and `TUCK_CLIPBOARD`,** not even for one command. Without the first it uses the user's texts and asks for ⌥T in every app. Without the second it writes to the user's clipboard, and what was there can't be brought back. Never start it with `open`, which drops both.

## Doctor

```
$D doctor
```

Changes nothing. It checks that there is a build, that it is newer than the sources, that its signature fits, that it isn't named like an installed Tuck, and that a copy starts and answers. It also says whether the screen is locked. `run` does this first and stops if it fails.

## Drive

```
$D list                                    # every feature, one line each
$D run                                     # all that can run beside a working user, about a minute
$D run shortcut settings                   # some
$D run in-front pocket --screen --wait 6   # the two that need a window in front; starts by itself when nobody touched the Mac for two minutes
```

**`--screen` and `measure.py` put a panel in front of whatever is on the screen.** Ask the person at this Mac first. Everything else stays out of sight.

Each feature is a function in `features.py` and is described in [features/](features/README.md). In it, `c` is one copy:

- `c("press", "shift+q")` runs the command line, which presses keys, clicks and types inside the hidden window through the window's own handling.
- `c.window()` is what the panel shows. `c.file("Q")` and `c.clipboard()` look at the disk and the clipboard, not at Tuck. Prefer them.
- `c.post()` posts a real shortcut for the whole Mac: ⌃⌥⇧⌘F14, which types nothing. Hold `b.keys` while a copy listens to it.
- `b.tool("ax", c.pid, "Change Q")` presses a control by its name, as VoiceOver would.
- `c.until(what, test)` waits for a result. Never sleep for one.
- `c.check(what, fine)` writes yes or NO in the diary.

On a busy Mac macOS lost up to a third of the posted presses, also with Tuck not running. So the press tool listens to its own shortcut, and `c.post()` sends a press again that reached nobody. A press that macOS passed on is never repeated: if Tuck misses it, the check fails.

A key press can be refused without an error. So check the effect of every press, never the answer to it.

While the screen is locked macOS delivers no shortcuts, shows no windows to other programs and answers nothing about names. The features that need those are then reported as not proven, and have to run again later.

## Evidence

`build/verified/<commit>/<feature>/` has `steps.txt`, each command with its answer and each check, and the pictures. `result.json` beside them has a line for each feature. `<commit>-changed` means that the sources had changes that weren't committed: don't cite such a run for a commit. Look at the pictures. They are the only proof of how something looks.

## Measure

```
git worktree add --detach SOME/FOLDER f66ed9a     # the last commit of the old app, once, then build the old app there with its own scripts
.claude/skills/verify-tuck/measure.py SOME/FOLDER/build/Tuck.app --out build/measured.txt
```

It runs the old and the new app in turn on the same made-up texts and prints the median, the range and the number of tries, with the load of the Mac. Times from a busy Mac are longer for both. Use a run with 0 errors at the lowest load you can get.

## Cleanup

Copies, their folders and their clipboards go away at the end of every run, also when a check fails. After a run that was killed: `ps -axo pid,command | grep -i tuck`, and end by process number only what runs from this repo with a folder in the temporary directory. Never use `killall Tuck`: the user may be using theirs. Old evidence under `build/verified` can be deleted.

## Helpers

- `tools.m` asks macOS for small things and posts key presses. Its first lines list them.
- `probe.m` and `ready.c` are loaded into both apps by `measure.py` and say when something happened.

## Keep the map true

A feature that a person can reach has a function in `features.py` and a file of the same name in `features/`. Add both with the feature. When a check needs something that can't be driven here, write that under Gotchas and in `docs/VERIFIED.md` as not proven.
