# Names for VoiceOver

Every control has a name and can be pressed through accessibility.

## Sub-features

- `names-keys`: "Q: " and the text, or "Q: empty".
- `names-switches`: say whether they are on.
- `names-press`: pressing by name does what a click does.

## How to get to it (user POV)

- Turn on VoiceOver and open the panel.

## Driving it with drive.py

Preconditions: an open screen, and the right to use accessibility for the program that runs `drive.py`.

- **All of it.** `drive.py run names-for-voiceover`.
- **Names.** `tools ax PID` lists what macOS finds in the window. `names.txt` has it.
- **Press.** `tools ax PID "Change Q"` opens the text.

## Gotchas

- While the screen is locked macOS answers nothing.
- What VoiceOver says aloud isn't proven.
