# The command line

Everything a person can do in the window, with answers in JSON.

## Sub-features

- `command-texts`: `state`, `read`, `copy`, `put`, `delete`, `move`, `undo`, `redo`, `import`, with or without the app.
- `command-window`: `open`, `close`, `window`, `press`, `type`, `click`, `drag`, `point`, `hold`, `screenshot`, with the app running.
- `command-errors`: `ok` is false, with a short `error` and a sentence in `say`.
- `command-private`: only this user can open the folder, the files and the socket.

## How to get to it (user POV)

- Run the program inside the app: `Tuck 2.app/Contents/MacOS/tuck help`.

## Driving it with drive.py

Preconditions: the 14 made-up texts.

- **Each command.** `drive.py run command-line` runs them and looks at the files.

## Gotchas

- `tuck` without words starts the app.
- `put Q -` reads the text from the input, so nothing private ends up in the shell's history.
