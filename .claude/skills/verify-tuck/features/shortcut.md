# Another shortcut

Settings changes ⌥T to other keys, and refuses those that are taken.

## Sub-features

- `shortcut-says`: says what ⌥T types without Tuck.
- `shortcut-record`: Change waits for the new keys. A letter alone doesn't count.
- `shortcut-taken`: keys that another app keeps, or macOS uses, are refused and the old ones stay.
- `shortcut-esc`: Esc keeps the old one.

## How to get to it (user POV)

- Settings (⌘,) → Change.
- Run `tuck settings shortcut alt+t`.

## Driving it with drive.py

Preconditions: an open screen.

- **All of it.** `drive.py run shortcut`.
- **Record.** `tuck press cmd+comma`, `tuck click Change`, `tuck press ctrl+alt+shift+cmd+f19`. Then `c.post()` opens the panel.
- **Taken.** `tools hold 105 9e0000` keeps ⌃⌥⇧⌘F13, and Tuck refuses it.
- **Proof.** `settings.png`, `recording.png`, `taken.png`.

## Gotchas

- macOS only tells of apps that keep a shortcut for themselves alone. With most apps both hear it, and nobody can find that out beforehand.
- Never record an everyday shortcut in a test. It then works for the whole Mac until the copy ends.
