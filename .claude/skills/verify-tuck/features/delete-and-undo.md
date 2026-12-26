# Delete and undo

Delete empties the key. Undo puts the text back on its own key, for a day and also after Tuck was closed.

## Sub-features

- `delete-button`: Delete in the text's own screen.
- `undo-button`: Undo beside the message, or ⌘Z.
- `redo`: ⇧⌘Z does it again.
- `undo-restart`: still there after a restart.
- `undo-reused`: a key that got a new text meanwhile gives that up first, then the old one returns.
- `undo-none`: says so when there is nothing left.

## How to get to it (user POV)

- Open a text and press Delete.
- Press ⌘Z while the keys show.
- Run `tuck delete Q`, `tuck undo`, `tuck redo`.

## Driving it with drive.py

Preconditions: the 14 made-up texts.

- **All of it.** `drive.py run delete-and-undo`.
- **Delete.** `tuck press shift+q`, `tuck click Delete`. `keys/Q.txt` is gone and the message begins with "Deleted".
- **Restart.** `tuck quit`, start again, `tuck press cmd+z`. The file is back.
- **Proof.** `deleted.png` and the files.

## Gotchas

- Undo never guesses. If another program changed the text meanwhile, it says so and changes nothing.
- The order after a kill is checked by the skill `verify-saving`, not here.
