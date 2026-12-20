# The book

Tab opens the book: the player's growth paths and the guild's tree, where
points from levelling up are spent (the top-right panel says
"[Tab] 1 punt te besteden"). Esc or Tab closes it. Buying a guild node unlocks
the Windmolen and the IJspegeltoren.

## Sub-features

- `book-open`: Tab opens the book and frees the mouse.
- `book-close`: Esc or Tab closes it and captures the mouse again.
- `book-spend`: clicking a growth step or guild node spends a point.

## How to get to it (user POV)

- In kaasmarkt, after picking a class, press `Tab`.

## Driving it with drive.sh

Preconditions:

- A kaasmarkt run with a class chosen. The player starts with 1 point.
- No proven scenario yet.

- **Open.** `tap TAB`, `wait 0.5`, `state open`, `shot 01_book`. `open.mouse_captured` is
  `false` and the screenshot shows the book.
- **Close.** `tap ESC`, `wait 0.5`, `state closed`. `closed.mouse_captured` is `true`.
- **Spend.** Needs a click on a card at its screen position. The driver clicks only at the
  window centre, so this is not drivable yet.
- **Proof.** The screenshot and the `mouse_captured` expects.

## Gotchas

- The driver has no step to click at a screen position. To prove `book-spend`, add one to
  `drive_module.gd` (an `InputEventMouseButton` with a `position`) and find the card's position
  from a screenshot.
- The snapshot has no field for points or unlocked towers yet; add `progress.points(me)` to
  `_snapshot()` in `drive_module.gd` before writing expects on spending.
