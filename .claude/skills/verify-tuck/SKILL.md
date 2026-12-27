---
name: verify-tuck
description: "Drive the real Tuck (a macOS panel of twenty keys that each copy a text, and its command line) and prove what a person can do with it: run all tests, start a hidden copy with its own data, press the shortcut, click, take pictures, and measure it beside the old Tuck. Use before saying that a change to Tuck works and after any change under Sources/."
---

# Verify Tuck

Tuck waits without a window, opens a panel with a shortcut, and puts a text on the clipboard with one key. The same program is its command line. Run everything from the repo's root.

```
./check                             # what changed since it last passed: the core, the build, the app, the model of saving
./check --fresh                     # everything
Tests/App/run.py dragging           # the app tests with these words in their name
Tests/App/run.py --try              # one copy with 14 made-up texts, until you press Return; prints how to give it commands
Tests/App/run.py --screen --wait 6  # the two that need the panel in front; start when nobody touched the Mac for two minutes
Tests/faults.py run 12              # plants a fault and shows which test finds it (`build` first)
```

**`--screen` and `measure.py` put a panel in front of whatever is on the screen.** Ask the person at this Mac first. Everything else stays out of sight. Prove that with `in-front -- COMMAND`, where that is installed.

**Never start the program without both `TUCK_TEST` and `TUCK_CLIPBOARD`,** not even for one command. Without the first it uses the user's texts and asks for ⌥T in every app. Without the second it writes to the user's clipboard, and what was there can't be brought back. Never start it with `open`, which drops both. `run.py` always sets both.

## Where a test goes

- **`Tests/Core`**: whatever Tuck decides, says or saves. One program on a made-up disk, clipboard and keyboard, without waiting. Nearly everything belongs here.
- **`Tests/App/run.py`**: only what the real app can show, which is real presses, the real clipboard, the drawn panel, starting and starting over. Three copies start once and every test puts its copy back. Wait for an event with `until`, never for a time.
- A new test counts once a planted fault in `Tests/faults.py` makes it fail.

## What to know

- On a busy Mac macOS lost up to a third of the posted presses, also with Tuck not running. So the helper listens to its own shortcut, and a press that reached nobody is sent again. One that macOS passed on is never repeated: if Tuck misses it, the test fails.
- Post only shortcuts with ⌃⌥⇧⌘. A plain key would end up in the app that the user is in.
- While the screen is locked macOS delivers no shortcuts and no names of controls. `run.py` then ends with 3: not proven, run it again later.
- Pictures, and each command with its answer, are in `build/made/seen` after a run.
- After a run that was killed: `ps -axo pid,command | grep -i tuck`, and end by process number only what runs from this repo with a folder in the temporary directory. Never `killall Tuck`: the user may be using theirs.

## Measure

```
git worktree add --detach SOME/FOLDER f66ed9a     # the last commit of the old app, once, then build the old app there with its own scripts
.claude/skills/verify-tuck/measure.py SOME/FOLDER/build/Tuck.app --out build/measured.txt
```

It runs the old and the new app in turn on the same made-up texts and prints the median, the range and the number of tries, with the load of the Mac. Times from a busy Mac are longer for both. Use a run with 0 errors at the lowest load you can get. `probe.m` and `ready.c` are loaded into both apps and say when something happened.
