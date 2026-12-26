# Use what you copied

What was copied in another app is offered for an empty key, selected, so typing replaces it.

## Sub-features

- `offer-empty`: an empty key opens with the copied text.
- `offer-button`: "Use what you copied" puts it in the box at any time.
- `offer-private`: a private clipboard, such as a password manager's, is never offered.
- `offer-own`: nor is a text that is already on a key.

## How to get to it (user POV)

- Copy something, open Tuck and press an empty key.

## Driving it with drive.py

Preconditions: three texts and a clipboard of the copy's own.

- **All of it.** `drive.py run use-what-you-copied`.
- **Offered.** `c.clipboard("copied elsewhere")`, `tuck press g`. `draft` and `selected` are that text.
- **Private.** `c.clipboard("a password", private=True)`. The box is empty and there is no button.
- **Proof.** `offered.png`.

## Gotchas

- With the real clipboard macOS may ask the person before a program reads it. Tuck then shows only the button. A named clipboard never asks, so that case isn't driven.
