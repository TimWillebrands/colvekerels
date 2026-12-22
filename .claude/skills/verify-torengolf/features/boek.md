# The book

Tab opens the book. The left page, "Jij", is the player's growth web: about
fifty linked nodes, with the start node of each class in that class's colour.
The player holds their own start for free and takes the other nodes one point
each, always next to one they hold already (points come from levelling up;
the top-right panel says "[Tab] 1 punt te besteden"). The right page, "Het
gilde", is the team's guild tree: what the guild can buy with team points,
each node under the one it needs; it unlocks the Windmolen, the IJspegeltoren,
the tokkelbaan and the springplank and makes them better. Esc or Tab closes
the book.

Without a class, or after C, the web is in choose mode: only the class starts
can be taken and the right page shows a class instead of the guild. See
[Choose a class](./ambacht-kiezen.md).

Both pages read the same way: gold is held or bought, a glowing ring can be
taken or bought now, a pale ring joins what you hold but needs a point, grey
is out of reach. A legend in the bottom-left corner says so. Hovering a node,
or walking to it with the arrow keys, shows its name, what it gives exactly
and why it can or cannot be taken.

## Sub-features

- `book-open`: Tab opens the book, frees the mouse and gives the web the keyboard.
- `book-close`: Esc or Tab closes it and captures the mouse again.
- `book-read`: hover or arrow keys show a node's full text.
- `book-spend`: clicking a glowing node, or Enter on it, takes it (web) or buys it (guild).
- `book-move`: dragging pans a page, the mouse wheel zooms it (`+` and `-` with the keyboard).

## How to get to it (user POV)

- In kaasmarkt, after picking a class, press `Tab`.

## Driving it with drive.sh

Preconditions:

- A kaasmarkt run with a class chosen. The player starts with 1 point and holds their start.

Proven scenario: `scenarios/boek.txt` (passed on the `bouwen` web, 2026-12-20).

- **Open.** `tap TAB`, `wait 0.6`, `state open`, `shot 01_book`. `open.mouse_captured` is
  `false` and the screenshot shows both pages.
- **Read and spend by keyboard.** `tap RIGHT` focuses the first node that can be taken and shows
  its text; `tap ENTER` takes it. `points` goes from 1 to 0 and `web_held` from 1 to 2.
- **Close.** `tap ESC`, `wait 0.5`, `state closed`. `closed.mouse_captured` is `true`.
- **Proof.** The screenshots and the `points`, `web_held` and `mouse_captured` expects.

## Gotchas

- The driver clicks only at the window centre, which is the gap between the pages. Spend with the
  arrow keys and Enter instead; the web has the keyboard as soon as the book opens.
- Buying for the guild needs team points, which come from beaten waves. `team_points` is in the
  snapshot. The guild page has no keyboard focus unless clicked.
- `tests/scherm_echt.gd` clicks nodes at their real screen positions (`screen_position(id)` on
  the map) and photographs the grown book, a node's text and a zoomed web.
