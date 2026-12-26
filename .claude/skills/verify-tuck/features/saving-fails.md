# Saving fails

When a text can't be saved, Tuck says why and keeps the words.

## Sub-features

- `fail-twice`: a text that is already on another key.
- `fail-meanwhile`: the text was changed by something else. A second Save replaces it knowingly.
- `fail-folder`: a folder that can't be written.
- `fail-long`: a text over 1 MB.

## How to get to it (user POV)

- Save while one of these is the case.

## Driving it with drive.py

Preconditions: the 14 made-up texts.

- **All of it.** `drive.py run saving-fails`.
- **Twice.** Put W's text on 1. The message is "This text is already on 2." and `keys/1.txt` is as it was.
- **Meanwhile.** `tuck put 1 …` while 1 is open in the window, then `tuck press return`.
- **Folder.** The check takes the right to write away from the folder, and gives it back.
- **Proof.** `twice.png`, `meanwhile.png`, `locked-folder.png` and the files.

## Gotchas

- A full disk has a feature of its own: [full-disk](full-disk.md).
