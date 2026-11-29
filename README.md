<img src="assets/icon.svg" width="64" height="64" alt="">

# Tuck

A macOS menu bar app that holds up to 20 pieces of text: prompts, links, replies. Click one to copy it.

<img src="assets/screenshot.png" width="320" alt="Tuck's panel with six saved entries">

- **New and Delete** are at the top. Delete shows a mark on each row. Click a row to remove it, and press ⌘Z to bring it back.
- **Copying** closes the panel and leaves your current app in front, so you can paste.
- **Saving the same text again** moves it to the top. At 20, New turns off until you delete one.
- **Right-click** the menu bar icon for Launch at Login and Quit.

| Key | Action |
| --- | --- |
| ⌘N | New |
| ↩ | Save, or copy the selected row |
| ⇧↩ | New line |
| ↑ ↓ | Select |
| ⌘⌫ | Delete the selected row |
| ⌘Z | Undo a delete |
| esc | Cancel or close |

Entries are stored unencrypted in `~/Library/Application Support/Tuck/entries.json`, readable only by your account. Tuck makes no network connections. Don't keep passwords in it.

## Build

Needs macOS 26 or later and the Xcode command line tools.

```sh
scripts/build.sh --install   # build, copy to /Applications, open
scripts/test.sh
```

`TUCK_DEMO_DIR=<folder> build/Tuck.app/Contents/MacOS/Tuck` runs with that folder's entries and a private clipboard.
