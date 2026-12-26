# Verified

All texts in the tests are made up. The tests were written anew on 27 December 2026. `./check` runs those whose files changed since they last passed, `./check --fresh` all of them.

| Part | What it proves | Last result |
|---|---|---|
| `Tests/Core` | Everything Tuck decides, says and saves, in one program on a made-up disk | 22 of 22 hold |
| `Tests/App/run.py` | What only the real app can show: real presses, the clipboard, the drawn panel, starting over. Three hidden copies | 19 of 25 hold. The other six need an unlocked screen. |
| `verify-saving/check.sh` | Every order of steps in saving, on a model (TLA+), and that each of its ten guards is needed | holds |

## Still to do

- **Run the app tests once with the screen unlocked.** Six need it: the shortcut, a quick key after it, another shortcut, no keys taken while closed, a full disk, and names for VoiceOver. An earlier form of these tests held on an unlocked screen.
- **Find out why the test "a key copies its whole text" sometimes fails.** With faults planted that have nothing to do with it, it failed in 4 runs, all on an unlocked and busy Mac. The reason wasn't kept. It then held each time on a locked screen. It may be the test, or Tuck.
- **Make the memory test stricter.** It doesn't notice when freed memory stays with Tuck.
- **Try two faults again on an unlocked screen**: "A key right after the shortcut goes to the app in front" and "VoiceOver doesn’t hear whether a switch is on".
- **Measure the times.** Before, on a Mac that was 21 to 60 % idle, each part once and added up: 811 s with nothing changed, 820 s after a small change, 1,086 s from nothing. The new times aren't measured yet, as the Mac was too busy.
- **Show that a change to each kind of file runs its part again.** Only the other half is shown: what didn't change isn't run again.
- **Checks on GitHub.** There are none yet.
- **`measure.py`** was changed to use the new helper and hasn't run since. `BUDGET.md` still counts the lines of the code before the tests were rewritten.

## The planted faults

73 faults were built into a copy of Tuck and switched on one at a time (`Tests/faults.py`). The new tests find 70, 38 of them in the core. One is missed and two are open, see above. The tests that were here before didn't run against these faults, so there is no comparison with them.

| The test | The faults it found |
|---|---|
| The core: whatever ends, fails or happens meanwhile, no text is lost or on another key | Two copies at once: no lock. A text is written in place. A text isn’t on the disk before it is renamed. Two keys trade in two steps. The change comes before its record. “Saved” is said before the folder is on the disk. The first texts are filled in where everybody looks. Undo doesn’t mark that it is going on. What was undone is forgotten before the new change is made. A change that was cut off counts as done. A key that can’t be read now looks empty. A text that was written in part counts as saved. |
| The core: every command does what it says, and says what it did | The old Tuck’s broken file counts as empty. The old texts arrive in another order. Bytes that aren’t text are changed and saved. A shortcut set by a command works only after a new start. |
| The core: another shortcut is taken only when it is free | Shortcuts of other apps are taken. Esc while choosing a shortcut leaves none. Settings aren’t kept. Closed while it waits for keys, it takes the next ones. |
| The core: a text that can’t be saved says why and keeps the words | A text that changed meanwhile is written over. A text can be on two keys. Saving asks nobody when the key changed. |
| The core: a shortcut has a name, says what it would type, and needs ⌘, ⌥ or ⌃ | A single letter can become the shortcut. F13 is called F12. Settings don’t say what ⌥T would type. |
| The core: a deleted text comes back to its own key | Undo only for an hour. After Delete there is no Undo. |
| The core: a text loses the space around it and nothing else | Two texts that only look the same count as one. The first line loses its indentation. |
| The core: words that aren’t saved survive closing, settings and undo | Closing the panel throws unsaved words away. ⌘, throws unsaved words away. |
| The core: a text of 1 MB is kept, one byte more is refused | 1 MB is counted in letters. |
| The core: the keys show what other programs do to the files | A file that isn’t text looks like an empty key. |
| The core: what was copied elsewhere is offered, and nothing private or already here | What is on a key already is offered again. |
| The core: a key copies its text, once, and the panel then closes | A key copies what it held when the panel opened. |
| The core: the first Tuck’s texts arrive in their order, once, and its file stays as it is | Finder shows another file than the broken one. |
| The core: the letters are the ones printed on the keyboard | A French keyboard shows & for 1. |
| The app: the panel is drawn, light | ↓ goes to the wrong key. The key that copies doesn’t light up. The keys show no text. A switch that is on is drawn as off. Nobody sees where the arrows are. |
| The app: it is small again a while after closing, in the same process, and never takes itself for a second copy | Two Tucks can run beside each other. Tuck starts itself over with unsaved words. |
| The app: ⇧ and a key, the pencil and a right click open a text, and the usual keys change it | ⌘Z in the text box changes the keys. ⌘X and ⌘C in the text box leave out the private mark. What ⌘Z brings back isn’t saved. |
| The app: every command works from a shell, without the app | A command that failed ends as if it had worked. Clipboard managers keep what Tuck copies. |
| The app: it waits without a window, and nobody else can open its files | Others on this Mac can read the texts. Others on this Mac can give commands. |
| The app: what was copied elsewhere is offered, selected | A password from the clipboard is offered. What was copied elsewhere is offered but not selected. |
| The app: the shortcut opens the panel and closes it, also after Tuck started itself over | Starting itself over, Tuck keeps its lock. Tuck stays large after closing. |
| The app: Delete, Undo, Move and dragging do what they say | Letting go on another key presses that one. Dragging trades with the key next to it. |
| The app: a text is typed, pasted and saved | A right click does nothing. ⇧Return saves. |
| The app: a command says when Tuck runs but doesn’t answer | A busy Tuck is reported as not running. |
| The app: a disk that is really full costs nothing, and Tuck still starts | On a full disk Tuck doesn’t start. |
| The app: starting Tuck a second time opens the first | Starting Tuck again shows nothing. |
| The app: a key pressed 40 to 250 ms after the shortcut copies, before there is a window | The panel stays after a key copied. |
| The app: closed, Tuck takes no key but its shortcut | For a moment after closing, Tuck still takes the keys. |
| The app: an open panel follows the files | What another program writes into a file isn’t seen. |
| The app: arrows, Tab and Return reach everything | Tab in the text box types a tab. |
| The app: every control has a name, and VoiceOver can press it | The pencils have no name for VoiceOver. |
| The app: the panel is drawn, dark | In the dark, the panel is light. |
| The app: another shortcut works at once, and keys that are taken are refused | Another shortcut works only after a new start. |

Writing the new tests showed four faults in Tuck itself, which are fixed: undo went on when it couldn't mark that it had begun, a folder or file that can't be read now counted as empty, a record could stay marked as going on, and a busy Tuck was reported as not running.

## Not tried

- **Your clipboard.** Every test copies to a clipboard of its own. The real one takes the same path in the code.
- **The two tests with the panel in front of other apps** (`run.py --screen`). They were proven for the build of commit `67f9147` and not since.
- **Opening at login.** The switch was tried without telling macOS, so your login items stay as they are.
- **Starting Tuck from the Finder,** as it would then read your real texts.
- **A power cut on a real disk.** The made-up disk relies on macOS keeping its word about what was flushed. The release build is no longer ended at each of its calls to the disk. The same code is, on the made-up disk.
- More than one screen, and an app that fills the screen.
- VoiceOver's voice, and dragging or pressing the pocket with a real mouse.
- Intel Macs.

## Two reviewers

Two reviewers got the finished code and its purpose, and not what we thought of it. Every fault they could show with a command was seen to fail first, then fixed. The ones that mattered:

- After "Use what you copied", ⌘Z could end Tuck.
- On a Turkish keyboard two keys showed the same letter.
- A save that failed took away what ⇧⌘Z could bring back.
- Leaving Settings while it waited for new keys switched the shortcut off.
- ⌘, threw away words that were not saved yet.
- ⌘C in the text box didn't carry the mark that keeps clipboard managers out.

Three more turned up while driving the app:

- The first opening after a rest could lose the keyboard within half a second and close itself.
- Tuck ended when the disk was full.
- On a busy Mac, Tuck could end when it started itself over to be small again: 14 of 264 times. Then ⌥T did nothing until Tuck was started again. The fixed one, run in turn with it, ended 0 of 264 times.

The numbers are in `BUDGET.md`.

## What can still go wrong

- **An app that only listens to ⌥T** can't be noticed. Then both open. An app that keeps the keys to itself is noticed.
- **A press in the few hundredths of a second when Tuck starts itself over** is missed. That happens once a minute after you log in, and again five minutes after you close the panel. The second time it waits until no key was pressed for 30 seconds.
- **Words you haven't saved** survive closing the panel, but not a crash or a restart of the Mac.
- **Typing in a text of 1 MB without a single line break** takes 0.6 to 0.8 seconds for each letter.
- **The command line** gets its words from the shell. Bytes that aren't text are changed on the way in. From the input, with `-`, they are refused.
- **A text file on a key that another program writes in the same instant** as Tuck can lose one of the two changes.
