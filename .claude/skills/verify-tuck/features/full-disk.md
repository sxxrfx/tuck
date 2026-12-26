# A full disk

Nothing is lost when the disk is full. The old text stays, the words stay in the box, and the next Save works once there is room.

## Sub-features

- `full-says`: it says that the disk is full.
- `full-keeps`: both the old text and the new words are still there.
- `full-later`: with room again Return saves them.

## How to get to it (user POV)

- Save a text while the disk is full.

## Driving it with drive.py

Preconditions: a disk image of 2 MB, mounted out of sight, that is filled to the last block.

- **All of it.** `drive.py run full-disk`. It makes the disk, fills it, saves, frees it and saves again.
- **Proof.** `full.png`, and `df` in `steps.txt`.

## Gotchas

- If a run is killed, `hdiutil info` may still list the image. Detach only one whose path has `full-disk-disk` in it.
