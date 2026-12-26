# The pocket in the menu bar

An icon in the menu bar that opens the panel. It is off at first, as Tuck then needs more memory while it waits.

## Sub-features

- `pocket-on`: the switch in Settings shows and hides it at once.
- `pocket-press`: pressing it opens and closes the panel.

## How to get to it (user POV)

- Settings → Pocket in the menu bar.

## Driving it with drive.py

Preconditions: `--screen`, like [in-front](in-front.md).

- **Run.** `drive.py run pocket --screen --wait 6`. The pocket is pressed through accessibility.
- **Proof.** `panel.png` and `names.txt`.

## Gotchas

- The panel and the pocket are both called Tuck. `tools ax PID Tuck bar` presses the one in the menu bar.
- A press with the real pointer isn't driven.
