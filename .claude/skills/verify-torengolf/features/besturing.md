# Controls

The page "Besturing" changes which key, mouse button or controller button an action is bound to, and sets the sensitivity and the Y axis.
Every action has two slots for the keyboard and mouse and two for a controller, so jump can be on the space bar and on mouse 4. A click on
a slot asks for a key; the next press is bound to it. When another action had that key, the two swap, and a red line says so ("Rennen
staat nu op Ctrl."), or says that the other action has no key now. Two actions that never work at the same time, such as turning a piece and
choosing a stroke, can share a key. A change works at once and is saved, and every key sign on the screen and on a board in a level shows
the new key.

## Sub-features

- `controls-menu`: the button "Besturing" of the start menu opens the page; "Terug" or Esc goes back.
- `controls-match`: F1 opens it during a match, and F1 or Esc closes it. It is also in the menu of the match ([pauze.md](./pauze.md)), and goes back to that.
- `controls-rebind`: click on a slot, then press a key or a mouse button, or scroll.
- `controls-swap`: the action that had the key gets the old key of the slot.
- `controls-cancel`: Esc, Start on a controller, or eight seconds without a key, changes nothing.
- `controls-clear`: a right click, Backspace or Delete empties the slot under the pointer; X does so on a controller.
- `controls-pad`: the tab "Controller" does the same for its buttons and triggers, and also works with a controller. The sticks cannot be rebound.
- `controls-view`: the slider for the sensitivity, and "Y-as": "Normaal" or "Omgekeerd". The mouse and the stick each have their own.
- `controls-shake`: "Trillen", "Aan" or "Uit", on the tab "Controller".
- `controls-reset`: "Standaard herstellen", pressed twice, restores the bindings, the sensitivity and the Y axis of the open tab.
- `controls-saved`: the settings are still there after a restart (`keuzes.txt`).

## How to get to it (user POV)

- In the start menu: the button "Besturing", beside "Beeld".
- In a match: `F1`, unless the build wheel or the end screen is open, or "Besturing" in the menu under Esc and Start.

## Driving it with drive.slarp

Preconditions:

- To begin in the start menu, the scenario has a line `# menu`; use `point menu besturing` and `point menu spelen` there.

Proven scenarios: `scenarios/besturing_menu.txt` (start menu, then a match with the new bindings) and `scenarios/besturing_in_het_spel.txt`
(F1, sensitivity and Y axis, scrolling, a controller, restoring the defaults).

- **Rebind.** `point toets crouch 1`, `click left`, `tap SHIFT`: `changed_bindings` has `toets_crouch_1=225` and `toets_sprint_1=224`.
- **Second slot.** `point toets jump 2`, `click left`, `tap mouse4`: `toets_jump_2=516`.
- **Play.** `down SHIFT`: `kolver_crouched` is `true`. `down mouse4`: `kolver_ground` is `air`.
- **Controller.** `point besturing controller`, `click left`, then the same with `pad rt`: `knop_crouch_1=101`.
- **Saved.** Run a second scenario with `--map=` and the folder `map` of the first run: `changed_bindings` is the same at its start.

## Gotchas

- `point toets ACTION N` only finds a slot that is in view in the list; scroll there with `wheel down` first. The names are those of
  `slarp/gastheer/handen.slarp`.
- `changed_bindings` only lists what differs from the defaults, as codes: SDL scancodes for keys, 512 and up for mouse buttons, 520 and 521 for
  scrolling up and down, 100 and 101 for the triggers, -1 for an empty slot.
- The keys that work the page itself (arrows, Enter, Esc, Start, A and B) are not on it and cannot be rebound.
