# The book

In a level with a guild table (`Gildetafel`) the book lies on it: walking up
to the table opens the book by itself, once per visit, and Tab opens it there
again. Anywhere else Tab and C only say "Het gildeboek ligt op de gildetafel.
Daar slaat men het open." While a wave runs it does not open by itself, but Tab
opens it at the table. In a level without a table Tab opens the book anywhere.
The left page, "Jij", is the player's growth web: about
fifty linked nodes, with the start node of each class in that class's colour.
The player holds their own start for free and takes the other nodes one point
each, always next to one they hold already (points come from levelling up;
the top-right panel says "2 punten en 1 gildepunt: naar de gildetafel", or at the table and in
a level without one "[Tab] 1 punt te besteden"). The second leaf (bookmark, or `2`),
"Het gilde", is the team's guild tree: what the guild can buy with team points.
Every base tower and way is for sale from the start; upgrades of one tower
exclude each other ("of" between them, the other struck through). A fusion such as the donderbus
needs two spirits: a badge "1/2" counts them, its text names the missing one
("2 van 3 nodig  ·  Nog Stokersgilde"), and pointing at it draws the links to what it needs. Esc or Tab closes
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

- `book-table`: walking up to the guild table opens the book, once per visit (a visit ends one
  second after walking away), not while a wave runs and not with something in hand.
- `book-refuse`: away from the table Tab and C open nothing and say where the book lies.
- `book-reminder`: before the first wave the wave board says how many points wait at the table.
- `book-open`: Tab opens the book, frees the mouse and gives the web the keyboard.
- `book-close`: Esc or Tab closes it and captures the mouse again.
- `book-read`: hover or arrow keys show a node's full text.
- `book-spend`: clicking a glowing node, or Enter on it, takes it (web) or buys it (guild).
- `book-fusion`: a guild node that needs several others stays shut, and says which are missing, until
  they are bought; then it can be bought.
- `book-move`: dragging pans a page, the mouse wheel zooms it (`+` and `-` with the keyboard).

## How to get to it (user POV)

- In a level with a guild table, walk up to it; or press `Tab` there.
- In a level without one, after picking a class, press `Tab`.

## Driving it with drive.slarp

Preconditions:

- An oefenspel run with a class chosen. The player starts with 1 point and holds their start.

Proven scenarios: `scenarios/gildetafel.txt` (the table, on `tests/gildetafel_baan.tscn`) and
`scenarios/boek.txt` (no table, on `tests/oefenbaan.tscn`). `scenarios/gilde_verbond.txt` buys in the
guild's tree, on `tests/gildespel.tscn`, which starts with four team points: the donderbus locked, half
way, open, bought, and its rival struck through.

- **At the table.** `face` it, `down W`, `until book_open == true 5`, `up W`. After `tap ESC` the
  book stays closed; `walkto` away, `wait 1` and come back opens it again.

- **Open.** `tap TAB`, `wait 0.6`, `state open`, `shot 01_book`. `open.mouse_captured` is
  `false` and the screenshot shows both pages.
- **Read and spend by keyboard.** `tap RIGHT` focuses the first node that can be taken and shows
  its text; `tap ENTER` takes it. `points` goes from 1 to 0 and `web_held` from 1 to 2.
- **Close.** `tap ESC`, `wait 0.5`, `state closed`. `closed.mouse_captured` is `true`.
- **Proof.** The screenshots and the `points`, `web_held` and `mouse_captured` expects.

## Gotchas

- `click` goes where the last `point` step put the pointer: `point web ID` or `point gilde ID` first. Or
  spend with the arrow keys and Enter; the leaf that is open has the keyboard. The pointer wins over
  the keys while it is on a node.
- Buying for the guild needs team points, which come from beaten waves. `team_points` is in the
  snapshot, and so are `guild_bought`, `guild_available` and `guild_closed`.
- `tests/scherm_echt.gd` clicks nodes at their real screen positions (`screen_position(id)` on
  the map) and photographs the grown book, a node's text and a zoomed web.
