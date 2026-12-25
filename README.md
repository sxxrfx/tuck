<img src="assets/icon.svg" width="64" height="64" alt="">

# Tuck

A macOS menu bar app that saves up to 20 pieces of text, such as prompts and links. Click one to copy it.

| Dark | Light |
| --- | --- |
| <img src="assets/list-dark.png" width="368" alt="Six saved entries in dark mode"> | <img src="assets/list-light.png" width="368" alt="Six saved entries in light mode"> |

## Download

[Download Tuck.zip](https://github.com/sxxrfx/tuck/releases/latest/download/Tuck.zip) or see [all releases](https://github.com/sxxrfx/tuck/releases).

Needs macOS 26 or later. The app is built for Apple silicon and Intel. It has only been run on macOS 27.3 on Apple silicon.

1. Unzip it and move Tuck to Applications.
2. Run this in Terminal, then open Tuck:

   ```sh
   sudo xattr -dr com.apple.quarantine /Applications/Tuck.app
   ```

macOS blocks Tuck otherwise, because it is not notarized by Apple. The command removes the mark macOS puts on downloaded apps, from Tuck only. It skips Apple's check of the app, so use it only on a copy from this page.

To do it without Terminal, open Tuck once, then go to System Settings > Privacy & Security, scroll down and click Open Anyway.

Tuck has no Dock icon. Look for the pocket in the menu bar.

## Use

### Copy

Click the menu bar icon, then click an entry. The panel closes and the app you were using stays in front.

<img src="assets/copy.gif" width="368" alt="Clicking an entry to copy it">

### New

Click +, type or paste, and press Return. New entries go on top.

<img src="assets/new.gif" width="368" alt="Adding an entry">

### Delete

Click the trash, click the entries to delete, then click the checkmark. ⌘Z brings a deleted entry back until you quit.

<img src="assets/delete.gif" width="368" alt="Deleting an entry and undoing it">

### Keyboard

With the panel open:

<img src="assets/keys.gif" width="368" alt="Selecting an entry with the arrow keys and copying it">

| Key | Action |
| --- | --- |
| ↑ ↓ | Select an entry |
| Return | Copy the selected entry, or delete it in delete mode |
| ⌘N | New |
| ⌘⌫ | Delete the selected entry |
| ⌘Z | Undo a delete |
| ⌘W | Close |
| Esc | Leave delete mode, or close |

While writing an entry:

| Key | Action |
| --- | --- |
| Return | Save |
| Shift-Return | New line |
| Esc | Cancel |

## Features

- Holds 20 entries. At 20 it says Full, and + turns off until you delete one.
- Saving text that is already there moves it to the top.
- Spaces and blank lines at the start and end of an entry are removed.
- Long entries show on one line. Hover over one to see more of it.
- An unfinished entry stays if you close the panel, until you quit.
- Click outside the panel to close it.
- Right-click the icon for Launch at Login and Quit.
- Follows the system light or dark appearance.

| Empty | Full |
| --- | --- |
| <img src="assets/empty-dark.png" width="368" alt="The empty panel"> | <img src="assets/full.png" width="368" alt="The panel with 20 entries"> |

## Data

Entries are saved in `~/Library/Application Support/Tuck/entries.json`, which only your macOS account can read. The file is not encrypted, so don't save passwords in it. Tuck makes no network connections.

If Tuck can't read the file, it says so and leaves it alone. When you add a new entry, it renames the old file to `entries-unreadable-….json` in the same folder instead of replacing it.

## Uninstall

Quit Tuck, then delete it from Applications. To delete your entries too, delete `~/Library/Application Support/Tuck`.

## Build

Needs the Xcode command line tools with Swift 6.2 or later.

```sh
scripts/build.sh            # build/Tuck.app
scripts/build.sh --install  # build, copy to Applications and open
scripts/build.sh --zip      # build/Tuck.zip for Apple silicon and Intel
scripts/test.sh             # run the tests
```

To run it with separate entries and a separate clipboard:

```sh
TUCK_DEMO_DIR=/tmp/tuck build/Tuck.app/Contents/MacOS/Tuck
```

## License

[MIT](LICENSE)
