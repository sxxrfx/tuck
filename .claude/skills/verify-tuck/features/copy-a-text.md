# Copy a text

Press a key and its whole text is on the clipboard. The key turns green and the panel closes by itself.

## Sub-features

- `copy-key`: a key copies its text and closes the panel after 0.14 s.
- `copy-click`: a click on the key does the same.
- `copy-private`: the copy is marked `org.nspasteboard.ConcealedType`, so clipboard managers that follow it don't keep it.
- `copy-held`: ⌥ may still be held from ⌥T.
- `copy-command`: `tuck copy Q`, also when Tuck isn't running.

## How to get to it (user POV)

- Open the panel and press the text's key, or click it.
- Run `tuck copy Q`.

## Driving it with drive.py

Preconditions: the 14 made-up texts.

- **All of it.** `drive.py run copy-a-text`.
- **Key.** `tuck open`, `tuck press q`. The answer has `"copied": "Q"`, and `c.clipboard()` has the text.
- **Closing.** Within a second `tuck window` says `"open": false`.
- **Click.** `tuck open`, `tuck click 3`. Every line of the text is there.
- **Proof.** `copied.png` shows the green key.

## Gotchas

- macOS empties a named clipboard when the last program that uses it ends, so `drive.py` reads it while the copy runs.
- The general clipboard takes the same path in the code but is never touched by these checks. It belongs to the user. Say so when you report.
