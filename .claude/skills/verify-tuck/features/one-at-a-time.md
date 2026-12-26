# One at a time

Starting Tuck while it runs opens the one that runs.

## Sub-features

- `second-start`: the second ends by itself and the first opens.
- `over`: a copy that starts itself over doesn't take itself for a second one and end.

## How to get to it (user POV)

- Open Tuck again from the Finder or Spotlight.

## Driving it with drive.py

Preconditions: the 14 made-up texts.

- **All of it.** `drive.py run one-at-a-time`.
- **Second.** Start the program again with the same folder. It ends with 0, and `tuck window` says the first is open.
- **Over.** `over.c` goes into one copy and tries the lock at the moment of `execv`. `over.txt` has to say `-rest free`.

## Gotchas

- Before `Door.hold(false)`, `execv` let go of the lock up to 15 ms late, and 14 of 264 copies ended at a load of 50. On a quiet Mac 45 of 45 went well, so counting copies that survive proves little. The check looks at the lock itself.
- Starting from the Finder goes through LaunchServices, which only tells the running copy to reopen. That message is not driven here.
