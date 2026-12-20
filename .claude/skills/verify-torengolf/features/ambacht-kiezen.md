# Choose a class

At the start of a kaasmarkt match a picker shows one card per class (Stoker,
Dijker). The player picks one; the top-right panel then shows the class, its
level and points, and a toast says "Je bent nu stoker." Between waves the
player can open the picker again and switch.

## Sub-features

- `class-start`: the picker opens by itself while the player has no class.
- `class-key`: a number key picks the matching card.
- `class-click`: clicking a card picks it.
- `class-change`: C opens the picker again between waves; Esc keeps the current class.

## How to get to it (user POV)

- Start a kaasmarkt match: the picker is already open.
- Press `1` or `2`, or click a card.
- Between waves, press `C`.

## Driving it with drive.sh

Preconditions:

- A kaasmarkt run (no `--ruleset`), at the start.

- **Picker is open.** `wait 3`, `state start`, `shot 01_class_picker`. `start.class` is `""`,
  `start.mouse_captured` is `false`, and the screenshot shows the cards.
- **Pick by key.** `tap 1`, `wait 1`, `state class_chosen`. `class_chosen.class` is `stoker`
  (`tap 2` gives `dijker`), `mouse_captured` is `true`, and the top-right panel names the class.
- **Change between waves.** `tap C`, `wait 0.5`, `state picker`: `mouse_captured` is `false`.
  `tap 2`, `wait 1`, `state changed`: `changed.class` is `dijker`. Not yet run.
- **Proof.** `expect start class == ""`, `expect class_chosen class != ""`, and the before and
  after screenshots.

## Gotchas

- Clicking a card needs a click at the card's screen position; the driver clicks only at the
  window centre, where no card is. Use number keys, and report `class-click` as not driven.
- During a wave the classes module may refuse a change (`can_change()`); try C in phase `wacht`
  or between waves.
- The picker frees the mouse. Any step that needs a captured mouse fails silently until a class
  is chosen or the picker is closed.
