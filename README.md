<img src="assets/icon.svg" width="64" height="64" alt="">

# Tuck

Twenty texts on the twenty keys under your left hand. Press ⌥T in any app, then a key, and that text is on the clipboard.

| Dark | Light |
| --- | --- |
| <img src="assets/panel-dark.png" width="420" alt="The panel in dark mode: twenty keys, fourteen with a text"> | <img src="assets/panel-light.png" width="420" alt="The panel in light mode"> |

Version 2 is not released yet. [Releases](https://github.com/sxxrfx/tuck/releases) has the first version, a list in the menu bar, and [its page](https://github.com/sxxrfx/tuck/tree/v1.0#download) says how to install it. To try this one, build it as described below.

It needs macOS 26 or later and has only been run on macOS 27.4 on Apple silicon.

## Use

| | |
| --- | --- |
| ⌥T | Open the panel, or close it |
| A key, or a click | Copy its text. The panel closes and the app you were using stays in front |
| An empty key | Write a text for it. It starts with what you copied, if macOS allows Tuck to read that without asking you |
| ⇧ and a key, the pencil, or a right click | Change the text, move it to another key, or delete it |
| Drag a key to another | Move the text. If there is one already, the two swap |
| ⌘Z, ⇧⌘Z | Undo and redo, for a day, also after closing |
| Arrows or Tab, then Return | The same without knowing the keys |
| ⌘, | Settings: another shortcut, opening at login, a pocket in the menu bar, Quit |
| Esc, ⌘W, or a click outside | Close |

While you write a text, Return saves it, ⇧Return starts a new line and Esc cancels.

The place of a key counts. On a French or Turkish keyboard the same twenty places show the letters printed there.

## Your texts

Each text is a plain file in `~/Library/Application Support/Tuck 2/keys`, such as `Q.txt`. Only your macOS account can read the folder. The files are not encrypted, so don't keep passwords in them. Tuck makes no network connections.

Every copy carries the mark that password apps use, and clipboard managers that respect it won't keep the text.

At the first start Tuck copies the texts of the first version from `~/Library/Application Support/Tuck/entries.json`, in the same order. It only reads that file.

To uninstall, switch off "Open when you log in", quit Tuck in Settings, and delete the app and `~/Library/Application Support/Tuck 2`.

## Command line

The app is also a command line tool that answers in JSON:

```sh
alias tuck="'/Applications/Tuck 2.app/Contents/MacOS/tuck'"
tuck copy Q
tuck put W "Thanks, I'll take a look today."
pbpaste | tuck put E -
tuck state
tuck help
```

## Build

Needs the Xcode command line tools with Swift 6.2 or later.

```sh
scripts/build.sh                        # build/Tuck 2.app for Apple silicon
ARCHS="arm64 x86_64" scripts/build.sh   # for Intel too, not tried on one
./check                                 # every test of what changed since it last passed; --fresh for all
swift scripts/icon.swift                # draws the icon again from assets/icon.svg
```

[docs/DECISIONS.md](docs/DECISIONS.md) says why it is built this way. [docs/VERIFIED.md](docs/VERIFIED.md) says what is tested and what isn't. `.claude/skills` says how to drive the real app out of sight (`verify-tuck`) and how the promise that no text is lost is checked (`verify-saving`).

## License

[MIT](LICENSE)
