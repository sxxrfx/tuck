# Settings

Opening at login, the pocket, where the files are, and Quit.

## Sub-features

- `settings-login`: a switch for opening at login.
- `settings-pocket`: a switch for the pocket in the menu bar. It is off at first.
- `settings-files`: Show in Finder.
- `settings-quit`: Quit Tuck.

## How to get to it (user POV)

- Click the gear, or press ⌘, while the panel is open.
- Run `tuck settings login on`.

## Driving it with drive.py

Preconditions: the 14 made-up texts.

- **All of it.** `drive.py run settings`.
- **Switches.** `tuck click "Open when you log in"`. `on` in the answer lists what is on.
- **Quit.** `tuck click "Quit Tuck"`. The process ends with 0.
- **Proof.** `on.png`.

## Gotchas

- In a test the login item is only a file named `login` and Finder isn't opened. The real calls, `SMAppService` and `selectFile`, are not proven.
