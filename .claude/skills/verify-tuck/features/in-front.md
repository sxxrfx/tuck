# In front of other apps

The panel takes the keyboard while the app in front stays in front, and gives it back as soon as a text is copied.

## Sub-features

- `front-keys`: real keys reach the panel.
- `front-app`: the app in front doesn't change.
- `front-back`: the keyboard is back while the key is still green, so ⌘V works at once.

## How to get to it (user POV)

- Press ⌥T while typing in another app.

## Driving it with drive.py

Preconditions: `--screen`: an open screen that nobody touched for two minutes, and `TUCK_SHOW=1`.

- **Run.** `drive.py run in-front --screen --wait 6` starts by itself when the screen is free.
- **Who has the keyboard.** `tools focus` sends ⌃⌥⇧⌘F20, which does nothing, and reads from macOS which process got it.
- **Proof.** `panel.png` has only Tuck's window, never what is behind it.

## Gotchas

- One plain Q is posted, only right after macOS said that the panel has the keyboard.
- Several screens, and an app that fills the screen, are not driven.
