# A quick hand

⌥T and a key pressed so fast that the window isn't there yet. The key still copies and types nothing in the app in front.

## Sub-features

- `quick-first`: the first opening after a long wait, when AppKit still has to load.

## How to get to it (user POV)

- Press ⌥T and a key 40 to 250 ms later.

## Driving it with drive.py

Preconditions: an open screen, and `-rest`, which starts a copy the way it is after a long wait.

- **All of it.** `drive.py run quick-hand`.
- **Ten pairs.** `tools quick MS CODE` posts the shortcut and then the key. At least 9 of 10 must copy.

## Gotchas

- The key is posted with ⌃⌥⇧⌘ held, so a press that Tuck misses does nothing in the app in front.
- One miss in ten is allowed because the Mac is often busy. More than that is a bug in `Hotkeys.catch` or `App.glance`.
