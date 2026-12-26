# Texts from the old Tuck

The first Tuck's texts arrive on the keys, in their order, once. Its file is only read.

## Sub-features

- `old-arrive`: up to 20 texts, on 1 to 5, Q to T, A to G, Z to B.
- `old-many`: says how many found no key. Settings brings them over later.
- `old-unreadable`: a file that can't be read stops everything until it is repaired or the person starts with empty keys.
- `old-untouched`: the old file stays as it was.

## How to get to it (user POV)

- Start the new Tuck for the first time on a Mac that has the old one.
- Run `tuck import`.

## Driving it with drive.py

Preconditions: `TUCK_OLD=FILE`, a made-up file in the old format.

- **All of it.** `drive.py run texts-from-the-old-tuck`.
- **Arrive.** The keys hold the texts in their order and the message says how many.
- **Too many.** 23 texts. The message says 3 are left, and Settings has "Bring over".
- **Unreadable.** Half a file. The screen is `unreadable`, and `tuck put` answers `"error": "old"`.
- **Proof.** `arrived.png`, `too-many.png`, `settings.png`, `unreadable.png`, and the old file byte by byte.

## Gotchas

- Never use the real `~/Library/Application Support/Tuck`. `TUCK_TEST` alone is enough to keep a copy away from it.
