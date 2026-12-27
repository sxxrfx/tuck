# Budget

One click or one key, and the text is on the clipboard. The target for each number is the old one divided by ten. Memory while waiting comes closest, with an eighth. Nothing reaches a tenth.

| | Old | Target | New | Least possible |
|---|---|---|---|---|
| Installed size | 0.72 MB | 0.072 MB | **0.34 MB** | |
| Memory, waiting | 36.5 MB (31 to 38) | 3.7 MB | **4.4 MB** (4.4 to 4.5) | 2.6 to 2.8 MB for a program that has a shortcut and nothing else |
| Processor time, waiting for a minute | 1.9 ms (0.1 to 4.8) | 0.2 ms | 0.4 ms (0.4 to 0.6) | 0 |
| Wake-ups, waiting for a minute | 3 (2 to 5) | 0 | 3 | 0 |
| Start until ready | 160 ms (116 to 481) | 16 ms | **71 ms** (56 to 93) | 50 to 70 ms for macOS to set up any program with a shortcut |
| Click on the pocket to panel | 26.6 ms (21 to 56) | 2.7 ms | **14.2 ms** (12 to 22) | 10.7 ms for a window that is drawn and waiting |
| Key to clipboard | 0.23 ms (0.11 to 0.53) | 0.02 ms | 0.31 ms (0.18 to 1.12) | |
| Lines of code | 1,219 | 122 | 1,877, and 2,373 of tests | |

The middle value, with the lowest and highest in brackets. Old and new were measured in turn on 26 December 2026 at 19:00 with nothing else busy, on the same 14 made-up texts: 6 copies each for waiting, 11 starts, 25 clicks and keys. `.claude/skills/verify-tuck/measure.py` does it again.

## Why not more

- **Size:** 0.30 MB of it is the program and 0.04 MB the icon. The rest is the signature and a page of settings for macOS.
- **Memory:** about 2.7 MB belongs to macOS as soon as a program listens to a shortcut. The old app's number changes from start to start: on a busy Mac one copy took 23 MB and another 65 MB. All of that difference is in macOS's store of small pieces, which grows with the number of processor cores that did the first work.
- **Processor time and wake-ups:** both apps do almost nothing. The old one varies too much to claim a gain.
- **Start:** nearly all of it is macOS. The new app starts itself twice, as only a fresh start can switch on the memory saving, and that is in the number.
- **Click to panel:** the window has to wait for the screen's next picture, up to 17 ms.
- **Key to clipboard:** not better. It reads the text from its file and adds the mark that keeps clipboard managers out. Nobody feels a tenth of a millisecond.
- **Lines:** more, not fewer. The old app had no shortcut, no changing of texts, no undo after a restart, no command line and no window for settings.

## The new app alone

| | |
|---|---|
| ⌥T to panel | 41 ms (31 to 62). A click takes 14 ms for the same opening, so the rest is probably the key press on its way through macOS |
| ⌥T to panel after a long rest | 103 ms (86 to 135), as it loads the parts for windows first |
| Memory with the panel open | 11.4 MB on the screen, 9.4 MB out of sight |
| Memory while a text is changed | 61.8 MB on the screen, a second after typing. Out of sight 15.9 MB. The difference is most likely macOS's text box, drawn by the graphics chip. How long it lasts wasn't measured on this build |
| Memory just after closing | 15.3 MB, measured out of sight |
| Memory five minutes after closing | 4.1 MB |
| Memory with the pocket in the menu bar | 10.6 MB |
