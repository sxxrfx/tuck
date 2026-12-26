# Open and close

⌥T opens the panel in any app and closes it again. Esc and ⌘W close it too.

## Sub-features

- `open-shortcut`: the shortcut opens it, and the next press closes it.
- `close-esc`: Esc closes it from the keys, and goes back to the keys from anywhere else.
- `close-w`: ⌘W closes it.
- `open-command`: `tuck open` and `tuck close`.

## How to get to it (user POV)

- Press ⌥T in any app.
- Open Tuck again from the Finder or Spotlight while it runs.

## Driving it with drive.py

Preconditions: an open screen, as macOS sends no shortcuts while it is locked.

- **All of it.** `drive.py run open-and-close`.
- **Ten presses.** `c.post()` posts ⌃⌥⇧⌘F14 for the whole Mac. After each one both `tuck window` and the list of windows on the screen must have changed.
- **Esc in a text.** `tuck press shift+q`, `tuck press esc`. The screen is `keys` and the panel is still open.

## Gotchas

- Never test with ⌥T itself: the user may have a Tuck that uses it.
- Hidden copies open behind every window. That the panel comes to the front is proven by [in-front](in-front.md).
