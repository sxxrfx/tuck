# One at a time

Starting Tuck while it runs opens the one that runs.

## Sub-features

- `second-start`: the second ends by itself and the first opens.

## How to get to it (user POV)

- Open Tuck again from the Finder or Spotlight.

## Driving it with drive.py

Preconditions: the 14 made-up texts.

- **All of it.** `drive.py run one-at-a-time`.
- **Second.** Start the program again with the same folder. It ends with 0, and `tuck window` says the first is open.

## Gotchas

- Starting from the Finder goes through LaunchServices, which only tells the running copy to reopen. That message is not driven here.
