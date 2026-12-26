# The letters of your keyboard

The place of a key decides which text it is, and the panel shows the letter printed there.

## Sub-features

- `letters-french`: A Z E R T on a French keyboard.
- `letters-german`: Y where US has Z.
- `letters-dvorak`: Dvorak, with signs.

## How to get to it (user POV)

- Use a keyboard layout other than US.

## Driving it with drive.py

Preconditions: `TUCK_LAYOUT=com.apple.keylayout.French`, which only this copy sees.

- **All of it.** `drive.py run letters-of-your-keyboard`.
- **Letters.** `tuck state` has `letters`, from the key's name on a US keyboard to the letter shown.
- **Place.** `tuck press q` presses the place of the US Q, whatever is printed there.
- **Proof.** `french.png`, `german.png`, `dvorak.png`.

## Gotchas

- The files and the command line always use the US names, so a text stays on its key when the layout changes.
- On a keyboard with Latin and other letters, the Latin ones are shown.
