# Verified

Checked at commit `cfd3c4c`, on the release build that `scripts/build.sh` makes from it, on 26 December 2026. All texts were made up.

## Every feature, in the real app

`.claude/skills/verify-tuck/drive.py` drives hidden copies of the app and looks at the files and the clipboard, not only at what Tuck says. Each step, with its answer and its pictures, is in `build/verified/cfd3c4c/`, which stays on this Mac.

All 24 are proven. 22 of them were driven out of sight: Open and close, Copy a text, A quick hand, See the whole text, Put a text on a key, Change a text, Use what you copied, Delete and undo, Move and swap, Files changed by other programs, Texts from the old Tuck, Saving fails, A full disk, One at a time, Another shortcut, Settings, The letters of your keyboard, Light and dark, Arrows and Tab, Names for VoiceOver, The command line, Small while it waits.

Two need a window in front, and ran by themselves when nobody had touched the Mac for two minutes (`build/verified/67f9147/`, the same build):

- **In front of other apps.** The panel takes the keyboard and the app you were in stays in front. A real press of Q copied, and the keyboard was back while the key was still lit.
- **The pocket.** Pressing it opens and closes the panel. Switched off, it is gone.

Not tried:

- **Your clipboard.** Every test copied to a clipboard of its own. The real one takes the same path in the code.
- **Opening at login.** The switch was tried without telling macOS, so your login items stay as they are.
- **Starting Tuck from the Finder,** as it would then read your real texts.
- More than one screen, and an app that fills the screen.
- VoiceOver's voice, and dragging or pressing the pocket with a real mouse.
- Intel Macs.

## No text is lost

`.claude/skills/verify-saving` checks the promise in two ways: a text that Tuck showed as saved is never lost and never changes its key by itself.

- **Every order of steps, on a model (TLA+).** Tuck can be killed, the power can go and the disk can be full at any step. With one copy and four changes that is 559,248 states, with two copies and three changes 297,160. The promise holds in both. There are ten guards in the code, and taking out any one breaks it.
- **The real program, at each of its calls to the disk.** It was ended, had its disk filled, wrote only half, or was paused while another copy made a change. 1,090 of 1,090 checks hold. The same checks found all three broken copies of the code.

The texts of the old Tuck arrive all or none, and a start that was cut off can be repeated. The old file stays byte for byte as it was.

`scripts/test.sh` adds 74 checks for odd texts and odd files.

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

After the last change to the app, the fix for that, everything above ran again. The numbers are in `BUDGET.md`.

## What can still go wrong

- **An app that only listens to ⌥T** can't be noticed. Then both open. An app that keeps the keys to itself is noticed.
- **A press in the few hundredths of a second when Tuck starts itself over** is missed. That happens once a minute after you log in, and again five minutes after you close the panel. The second time it waits until no key was pressed for 30 seconds.
- **Words you haven't saved** survive closing the panel, but not a crash or a restart of the Mac.
- **Typing in a text of 1 MB without a single line break** takes 0.6 to 0.8 seconds for each letter.
- **The command line** gets its words from the shell. Bytes that aren't text are changed on the way in. From the input, with `-`, they are refused.
- **A text file on a key that another program writes in the same instant** as Tuck can lose one of the two changes.
