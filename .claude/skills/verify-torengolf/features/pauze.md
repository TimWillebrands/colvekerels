# The menu of a match

Esc, or Start on a controller, opens a sheet of paper over the game: "Verder spelen", "Besturing", "Beeld", "Geluid", "Kapstok",
"Terug naar het korpshuis" in a level of a campaign, "Naar het startmenu" and "Spel sluiten". For who plays alone it is called "Pauze" and the match stands
still behind it: a kolver in the middle of a jump hangs there. The music plays on, softer. With others it is called "Menu", the
match goes on, and a line says so. What ends the match asks "Zeker weten?" first.

Who plays alone also gets it without asking: when another window comes in front, and when the controller that they play with loses its
connection; then it says so in red.

## Sub-features

- `menu-open`: Esc or Start opens it, when no other screen is open; else they close that screen.
- `menu-still`: alone the match stands still, and goes on where it was.
- `menu-online`: with others it goes on, and the mouse is free meanwhile.
- `menu-sheets`: "Besturing", "Beeld" and "Geluid" lie in its place, and Esc, B or "Terug" goes back to it.
- `menu-away`: it opens by itself when the player turns to another window, or the controller goes. Only alone.
- `menu-leave`: back to the korpshuis, the start menu, the editor for who tries a level there, or out of the game; each asks once more.
- `menu-clean`: what closes it (a click, A, B, Esc) does nothing in the game.

## How to get to it (user POV)

- In a match: `Esc`, or `Start` on a controller; over the end screen too, which comes back after it.
- "Geluid", "Beeld" and "Besturing" are in the start menu as well.

## Driving it with drive.slarp

Preconditions:

- No other screen is open: in oefenspel choose a class first (`tap 1`).

Proven scenario: `scenarios/pauze.txt`.

- **Open.** `tap ESC` in the middle of a jump: `menu_open` and `still` are `true`, `mouse_captured` is `false`, and `kolver_y` stays as it is.
- **A sheet.** `point pauze geluid`, `click left`, `tap LEFT` turns it down; `tap ESC` goes back to the menu.
- **Go on.** `tap ESC`: `menu_open` and `still` are `false`, `mouse_captured` is `true`.
- **Turn away.** `away`: the menu is open.
- **A controller.** `pad START`, `pad A`: back in the game, and the kolver does not jump. `unplug`: the menu is open, `pad_active` is `false`.
- **Leave.** `point pauze startmenu`, `click left` twice: `menu` is `menu`.

## Gotchas

- `still` is about the match; `until` and `wait` go by the time of the player, and go on.
- A run has no sound. That the sliders turn the sound down is in `slarp/partij/luidheid.slarp` and no scenario hears it.
- A session with others is in `scenarios/veld_hosten.txt`; the menu there is not in a scenario.
