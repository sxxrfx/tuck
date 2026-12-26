# Change a text

⇧ and the key, the pencil, or a right click open a text to change it.

## Sub-features

- `change-shift`: ⇧ and the key. While ⇧ is held the keys show it.
- `change-pencil`: pointing at a key shows a pencil.
- `change-undo`: Undo and ⌘Z bring the old text back.
- `change-inside`: ⌘Z, ⇧⌘Z, ⌘X, ⌘C, ⌘V and ⌘A work in the text box.
- `change-esc`: Esc keeps the old text.
- `change-draft`: words that aren't saved are still there after closing.

## How to get to it (user POV)

- Hold ⇧ and press the key, click its pencil, or click it with the right button.

## Driving it with drive.py

Preconditions: the 14 made-up texts.

- **All of it.** `drive.py run change-a-text`.
- **Shift.** `tuck hold shift`, a picture, `tuck hold nothing`. Then `tuck press shift+q`. `draft` is Q's text.
- **Pencil.** `tuck point W`, `tuck click "Change W"`.
- **Unfinished.** `tuck press shift+e`, type, `tuck close`, `tuck open`. `draft` has the words.
- **Proof.** `holding-shift.png`, `changing.png`, `pencil.png`.

## Gotchas

- ⌘Z in the text box takes back typing. ⌘Z on the keys takes back the last change of a text.
- Unfinished words live only in memory. They are gone when Tuck ends.
