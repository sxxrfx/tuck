# Move and swap

A text goes to another key. On a key that has a text, the two trade places.

## Sub-features

- `move-button`: Move, then the new key.
- `move-drag`: dragging a key onto another.
- `swap`: onto a key with a text.
- `move-undo`: ⌘Z moves back.
- `move-esc`: Esc moves nothing.

## How to get to it (user POV)

- Open a text, press Move, then press the new key.
- Drag one key onto another.
- Run `tuck move Q W`.

## Driving it with drive.py

Preconditions: the 14 made-up texts.

- **All of it.** `drive.py run move-and-swap`.
- **Move.** `tuck press shift+q`, `tuck click Move`, `tuck press b`. `keys/B.txt` has the text and `keys/Q.txt` is gone.
- **Swap.** `tuck click "Move to W"` while moving, or `tuck drag 2 3`.
- **Proof.** `moving.png`, `swapped.png` and the files.

## Gotchas

- Move isn't offered while words aren't saved.
- `tuck drag` makes the events inside the window. The real pointer stays where it is.
