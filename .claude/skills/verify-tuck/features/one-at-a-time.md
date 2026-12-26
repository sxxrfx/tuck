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
- **Over.** 48 copies start themselves over after a second (`TUCK_PATIENCE=5`), and all still run three seconds later.

## Gotchas

- `over` depends on how busy the Mac is. Before `Door.hold(false)`, `execv` let go of the lock up to 15 ms late: 14 of 264 copies ended at a load of 50, and hardly any on a quiet Mac. After a change to the lock run it a few times while something else is busy.
- Starting from the Finder goes through LaunchServices, which only tells the running copy to reopen. That message is not driven here.
