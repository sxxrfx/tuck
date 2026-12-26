# Try it

```
scripts/build.sh
open "build/Tuck 2.app"
```

1. The panel opens by itself the first time. Copies of your texts from the old Tuck are on the keys, in the same order. The old Tuck, its file and its icon in the menu bar stay as they are, and both can run at once.
2. Press ⌥T in any app, then the key of a text. The text is on the clipboard. Paste it with ⌘V.
3. Press an empty key to put a text on it. Hold ⇧ and press a key to change its text, or point at it and click the pencil.
4. ⌘Z takes back the last change.
5. ⌘, or the gear opens Settings: other keys instead of ⌥T, opening at login, the pocket in the menu bar, and Quit.

There is no icon in the Dock or the menu bar. If you use ⌥T to type "†", change the shortcut in Settings.

Your texts are in `~/Library/Application Support/Tuck 2/keys`, one file for each key. To undo the trial, quit Tuck in Settings and delete `~/Library/Application Support/Tuck 2`. If you switched on opening at login, switch it off first.

The same program is the command line. Start with `"build/Tuck 2.app/Contents/MacOS/tuck" help`.
