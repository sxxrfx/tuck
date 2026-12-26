# Put a text on a key

Press an empty key, type or paste, and press Return.

## Sub-features

- `put-type`: an empty key opens the text box.
- `put-lines`: ⇧Return is a new line, Return saves.
- `put-button`: Save does the same as Return.
- `put-paste`: ⌘V pastes, with every line.
- `put-blank`: nothing but spaces isn't saved.
- `put-cancel`: Cancel and Esc leave the key empty.

## How to get to it (user POV)

- Open the panel and press a key without a text.
- Run `tuck put G "a text"`.

## Driving it with drive.py

Preconditions: no texts, which also shows what a new user sees.

- **All of it.** `drive.py run put-a-text`.
- **Empty.** `tuck open`. The line below says "Press a key to put a text on it".
- **Type.** `tuck press g`, `tuck type "first line"`, `tuck press shift+return`, `tuck type …`, `tuck press return`. The file `keys/G.txt` has exactly what was typed, also quotes and two dashes.
- **Proof.** `empty.png`, `typing.png`, `saved.png`, and the file, not what the window says.

## Gotchas

- Spaces and empty lines at the start and end are taken off.
- What was copied elsewhere may already be in the box. See [use-what-you-copied](use-what-you-copied.md).
