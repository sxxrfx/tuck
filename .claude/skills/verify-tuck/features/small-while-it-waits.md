# Small while it waits

Some minutes after closing, Tuck starts itself over in the same process and is small again.

## Sub-features

- `rest`: under 7.5 MB, and at least 4 MB less than while open.
- `rest-draft`: not while words aren't saved.
- `rest-shortcut`: the shortcut still opens it.

## How to get to it (user POV)

- Close the panel and leave it for five minutes.

## Driving it with drive.py

Preconditions: `TUCK_PATIENCE=1`, a second instead of five minutes.

- **All of it.** `drive.py run small-while-it-waits`. `steps.txt` has the memory before and after.
- **Numbers.** For numbers to publish use `measure.py`, which leaves both apps alone for a minute.

## Gotchas

- About 2.4 MB of the memory is macOS's own list of all apps. It comes and goes as apps are installed, so 4.3 to 7 MB is normal.
- With the pocket in the menu bar Tuck doesn't rest.
