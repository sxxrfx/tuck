---
name: verify-saving
description: "Prove that Tuck never loses a saved text or puts it on another key by itself: a TLA+ model of saving, undo, the first start and two copies at once, and a run that ends, pauses and starves the real program at every step. Use after any change to Sources/Core/Store.swift or Files.swift, to the names or format of files in Tuck's folder, or when someone reports a lost, doubled or moved text."
---

# Verify saving

**The promise.** A text that Tuck has shown as saved is never lost and never changes its key by itself, whichever moment the app is killed, the disk is full, or two copies run at once. The texts of the first Tuck all arrive, and that can be repeated.

**The harm.** Someone presses Q in a hurry and sends what is on the clipboard. If the wrong text is there, it is sent. If a text is gone, it may exist nowhere else.

## Run it

```
.claude/skills/verify-saving/check.sh           # the model, and each guard taken out: about a minute
.claude/skills/verify-saving/steps.py           # the real program at every step: one to two minutes
.claude/skills/verify-saving/steps.py --broken  # three broken copies of the real code, which must fail
```

`check.sh` needs Java and `tla2tools` 1.7.4 at `~/.cache/tla/` or in `$TLA`. Its files go to a temporary folder and are deleted. Every line has to begin with `ok`. A line that says it stopped early proves nothing.

Two tools, because there are two questions. Whether events can happen in a bad order is one for a model checker, which tries every order. Whether the code does what the model says is one for the code: `step.c` is loaded into the release build and ends it before each of its calls to the disk, lets that call fail as on a full disk, writes only half, or pauses it while another copy makes a change.

## What is checked

| In the model | In plain words |
|---|---|
| `Whole` | No key ever holds part of a text. |
| `Kept` | What "saved" was said about also survives a power cut. |
| `OnlyAsked` | A key changes only because someone asked for that change while the key held what they saw, and what leaves a key is in a record. |
| `InOrder` | Undo and redo lead to what the keys held before or after a change, never to a mix that nobody asked for. |
| `RedoStays` | What was taken back can be done again until a newer change was made. |

Each guard in the code has a switch in the model. With the switch off the model must break:

| Switch | In the code |
|---|---|
| `Lock` | `flock` in `Store.locked` |
| `Compare` | `holds(change.before, …)` before anything changes |
| `Aside`, `Flush` | `Files.write` to `new`, with `F_BARRIERFSYNC`, then a rename |
| `OneStep` | `renamex_np` with `RENAME_SWAP` or `RENAME_EXCL` in `perform` |
| `RecordFirst` | the record is on the disk before the keys change |
| `Settle` | `Files.settle(keys)`, with `F_FULLFSYNC`, before a change is marked as done |
| `FillAside` | the first start fills `keys-new` and then renames it |
| `Marks` | `.now` on a record while its change is going on, and `tidyRecords` |
| `Late` | `tidyRecords` forgets what was taken back only after a newer change was made |

`steps.py` checks on the real files that after each try the keys hold the state before the change or after it, that the answer was true, that undo and redo walk through states that were really there, and that the same change still works.

## Bounds, and what is left out

- The model has two keys. One copy makes up to four changes, or two copies make three. `DEEP=1` adds one. Kills and power cuts can happen at any point.
- `steps.py` ends the program between its calls to the disk. It can't cut the power, so that a flushed file survives rests on macOS keeping its word about `F_BARRIERFSYNC` and `F_FULLFSYNC`.
- Two copies are paused at each step of one while the other makes a whole change. Other orders of two copies are only in the model.
- Left out: other programs that write into the files in the same instant, disks that are not APFS or HFS+, records of more than a day ago, and that a person overlooks a message.

## When something fails

1. Read a model result with the pstack `/statechart` skill. It tells the shortest path to a failure in plain words, and draws how the system moves when all is well.
2. Do the same steps with the real program: `STEP_AT` and `STEP_DO` in `step.c` stop it at one call. If the files are wrong, it is a bug in the code. Fix it there, and keep the model.
3. If the real program can't take those steps, the model is wrong. Correct the action to match the lines of code it stands for. Never weaken one of the five promises to get a pass.
4. If the change was intended, change the model with the code, and check that each switch still breaks it.

## What this covers

Confirmed to describe the code at commit `843e8a7`. Move that forward only after you have read the difference and found that the model still fits it: `git diff 843e8a7 -- Sources/Core`. The pstack skill `/maintain-formal-verification-skill` helps with that.

| Check | Covers |
|---|---|
| `Keys.tla` Start, Fill, Filled | `Store.open` |
| Take, Tidy, Happened, Clear | `Store.locked`, `tidyRecords` |
| DoCompare, Record, Mark, Tell | `Store.make`, `mark` |
| Pick, AsBefore | `Store.undo` |
| Write, Written, Change, DoSettle | `Store.perform`, `Files.write`, `Files.settle` |
| `steps.py` | all of the above in the release build, through the command line |
| `Tests/main.swift` | odd texts, odd files, too many texts, records of a day ago |
