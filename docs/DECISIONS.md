# Decisions

**Essence.** One key, and the text is on the clipboard.

The numbers are in [BUDGET.md](BUDGET.md), and what was tried on the real app is in [VERIFIED.md](VERIFIED.md).

## The panel

- **Twenty texts on twenty keys.** Ten designs were drawn and three finished. In this one a text stays where it is, so your hand can learn it. It takes more of the screen than a list.
- **The place of a key counts, the letter is only its label.** The panel shows what your keyboard prints there. All 122 Latin layouts on this Mac give twenty different letters. A person who changes layout keeps every text in its place.
- **There is no 21st text.** The left hand reaches twenty keys. When all are full, open one and put something else on it, or move it.
- **⌥T opens it.** On a US keyboard ⌥T types "†" when Tuck isn't running, and Settings says so. You can pick other keys there. If macOS or another app keeps the keys to itself, Tuck says that when you open it and doesn't pretend to have them.
- **Tuck only copies.** Pasting for you would need permission to control other apps. That is the user's choice, so it isn't in. `Tuck.copy(_:)` has the place for it.
- **The panel gives the keyboard back before it is gone.** The key stays lit for 0.14 seconds, and ⌘V already works in your app.
- **Keys pressed before the window is there count.** After ⌥T, Tuck asks macOS for the twenty keys for a moment. ⌥T and Q pressed quickly copy Q and type nothing in your app.
- **Every copy is marked as private,** with the mark that password apps use, so clipboard managers that respect it don't keep it. In return, Tuck never offers you a text that carries this mark.
- **An empty key starts with what you copied** only if macOS allows Tuck to read the clipboard without asking you. Otherwise there is a button.
- **The same text can't be on two keys.** Tuck says where it already is.
- **⌘Z works for a day, also after closing.** A deleted text comes back on its own key. If something else is on that key by then, Tuck refuses and says so.
- **The pocket in the menu bar is a switch, off at first.** macOS needs all of AppKit for it, all the time.
- **⌘Q does nothing.** It is next to ⌘W, and a Tuck that isn't running can't answer ⌥T. Quit is in Settings.
- **The look is flat with one accent,** and the panel appears without motion. Cream and large letters are only for the first start, when nothing is on the keys.

## Saving

- **One plain text file for each key,** `keys/Q.txt`. You can read, change and copy them without Tuck. A change by another program shows at once.
- **A text is written beside its place and moved there in one step.** Two texts trade places in one step too.
- **What a change replaces is written down first,** in `undo`, and stays for a day.
- **Tuck changes a key only if it still holds what you saw.** Otherwise it says what is there now.
- **One lock for all copies of Tuck,** so the command line and the panel can't cross.
- **The first Tuck's file is only read.** Its texts go to the keys in their order, at the first start, all or none. Texts that are missing later can be brought over again in Settings.
- **A text can be 1 MB long.**

## The program

- **Swift and AppKit, no packages.** The first Tuck was that too. Rust would call the same AppKit through another layer.
- **It waits without AppKit.** AppKit holds most of the memory, and a program can't let go of it. So Tuck first only listens for the shortcut and the command line, and the first press opens AppKit in the same process.
- **It starts itself over to be small again.** Five minutes after closing, `execv` puts a fresh copy into the same process. It waits as long as a text is unfinished. The same happens once, a minute after the start, because macOS loads 3 MB when a window manager greets a new app.
- **`ReceiveNextEvent` waits for the shortcut.** Private calls would rest at 2.7 MB. After an update of macOS they could stop working without a sign, and then ⌥T is dead.
- **The panel is drawn into one picture by the processor.** The second time a view draws in macOS's own way, it uses the graphics chip, and that costs 60 MB.
- **The private mark is put on the clipboard before the text,** so a program that watches the clipboard never sees the text without it.
- **`RegisterEventHotKey` for the shortcut.** It needs no permission.
- **The window and the command line share their commands.** They talk over a Unix socket that only you can open. There is no network port.
- **cua-driver** isn't bundled and Tuck doesn't need it. Every control has a name, so the copy on your Mac can press them.
- **Its own name and folder until you switch.** The app is `Tuck 2`, `io.github.sxxrfx.tuck2`, and its files are in `~/Library/Application Support/Tuck 2`.

## Left out

The trash mode, the counter, Launch at Login behind a right click, `--install`, and the renaming of unreadable files. The way of saving no longer needs the last one.

## Skipped in Claude Code

- Cursor's canvas for results: the live page shows them.
- pstack's reviewers from other companies: two Claude models reviewed the code, as the brief says.
