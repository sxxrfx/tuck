# Arrows and Tab

Everything can be reached without the pointer.

## Sub-features

- `arrows`: arrow keys go from key to key, by place.
- `arrows-return`: Return or Space presses what has the ring.
- `tab`: Tab also reaches the pencils, buttons and Settings, ⇧Tab goes back.
- `tab-box`: Tab leaves the text box.

## How to get to it (user POV)

- Open the panel and press an arrow key or Tab.

## Driving it with drive.py

Preconditions: the 14 made-up texts.

- **All of it.** `drive.py run arrows-and-tab`.
- **Arrows.** `tuck press right` gives `focus` "1: …", `tuck press down` "Q: …".
- **Tab.** `tuck press tab tab` gives "Change 1".
- **Proof.** `focus.png` shows the ring.

## Gotchas

- The ring is away again the next time the panel opens.
