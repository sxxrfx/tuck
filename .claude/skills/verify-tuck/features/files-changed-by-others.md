# Files changed by other programs

Each text is a plain file. What another program does to it shows at once.

## Sub-features

- `files-command`: the command line, in an open panel.
- `files-editor`: a text editor that saves by renaming.
- `files-unreadable`: a file that isn't text shows as that, and is never written over.

## How to get to it (user POV)

- Settings → Show in Finder, and change a file.

## Driving it with drive.py

Preconditions: the 14 made-up texts.

- **All of it.** `drive.py run files-changed-by-others`.
- **Editor.** Write `keys/W.txt~` and rename it. The key shows the new text.
- **Not text.** Write other bytes to `keys/E.txt`. Copying, changing and moving onto it are refused, and the bytes stay.
- **Proof.** `unreadable.png` and the file.

## Gotchas

- An open panel hears of a change in the folder. A program that writes into the file itself is seen at the next opening.
