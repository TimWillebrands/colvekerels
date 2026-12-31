# The book

In a level with a guild table (`gildetafel`) the book lies on it: walking up
to the table opens the book by itself, once per visit, and Tab opens it there
again. Anywhere else Tab and C only say "Open het boek aan de gildetafel."
While a wave runs it does not open by itself, but Tab opens it at the table.
In a level without a table Tab opens the book anywhere.

The book has two spreads, each with a bookmark at the top that says how many
points are free there: "Jij" and "Het gilde". It opens at the one that has
points to spend. "Jij" is the player's growth web: linked nodes, with the start
node of each class in that class's colour. The player holds their own start for
free and takes the other nodes with points, always next to one they hold
already (points come from levelling up; the top-right panel says "2 punten en
1 gildepunt · gildetafel", or at the table and in a level without one
"[Tab]" before it). "Het gilde" is the team's guild tree: what the team can buy
with guild points. Every base tower and way is for sale from the start; upgrades of one
tower exclude each other ("of" between them, the other struck through). A fusion such as
the donderbus needs two spirits: a badge "1/2" counts them, its text names the missing one
("2 van 3 nodig  ·  Nog Stokersgilde"), and pointing at it draws the links to what it needs.
Esc or Tab closes the book.

Without a class, or after C, the web is in choose mode: only the class starts
can be taken and a right page tells about a class. See
[Choose a class](./ambacht-kiezen.md).

Both spreads read the same way: gold is held or bought, a glowing ring can be
taken or bought now, grey is out of reach. A legend in the bottom-left corner
says so. Pointing at a node, or walking to it with the arrow keys, shows its
name, what it gives exactly and what it costs.

## Sub-features

- `book-table`: walking up to the guild table opens the book, once per visit (a visit ends one
  second after walking away), not while a wave runs and not with something in hand.
- `book-refuse`: away from the table Tab and C open nothing and say where the book lies.
- `book-reminder`: the panel at the top right says how many points wait, and where.
- `book-open`: Tab opens the book, frees the mouse and gives the web the keyboard.
- `book-turn`: 1 and 2 turn to a spread, or a click on its bookmark; LB and RB on a controller.
- `book-close`: Esc or Tab closes it and catches the mouse again.
- `book-read`: hover or arrow keys show a node's full text.
- `book-spend`: clicking a glowing node, or Enter on it, takes it (web) or buys it (guild).
- `book-fusion`: a guild node that needs several others stays shut, and says which are missing, until
  they are bought; then it can be bought.
- `book-move`: dragging pans a spread, the mouse wheel zooms it.

## How to get to it (user POV)

- In a level with a guild table, walk up to it; or press `Tab` there.
- In a level without one, after picking a class, press `Tab`.

## Driving it with drive.slarp

Preconditions:

- A run with a class chosen. The player starts with 2 points and 1 guild point, and holds their start.

Proven scenarios, both on `--ruleset=oefenbaan`: `scenarios/boek.txt` (no table) and
`scenarios/gildetafel.txt` (its `# in` line puts a table there); with a controller
`scenarios/pad_bouwen.txt`, which also turns to the guild.

- **At the table.** `face` it, `down W`, `until book_open == true 5`, `up W`. After `tap ESC` the
  book stays closed; `walkto` away, `wait 1` and come back opens it again.

- **Open.** `tap TAB`, `wait 0.6`, `state open`, `shot 01_book`. `open.mouse_captured` is
  `false` and the screenshot shows the web.
- **Read and spend by keyboard.** `tap RIGHT` focuses the first node that can be taken and shows
  its text; `tap ENTER` takes it. `points` goes from 2 to 1 and `web_held` from 1 to 2.
- **Spend by mouse.** `point web smidsvuur`, `click left`; `point gilde ID` on the spread of the guild.
- **Turn.** `tap 2`, `state gilde`: `guild_open` is `true`; `tap 1` turns back.
- **Close.** `tap ESC`, `wait 0.5`, `state closed`. `closed.mouse_captured` is `true`.
- **Proof.** The screenshots and the `points`, `web_held` and `mouse_captured` expects.

## Gotchas

- `point web ID` and `point gilde ID` need their spread open and the node on it: `tap 2` first for the guild. The ids are those in
  `wereld/waarden/groeiweb.slarp` and `wereld/waarden/gilden.slarp`.
- Buying for the guild needs guild points, which come from beaten waves. `team_points` is in the snapshot.
- In choose mode the number keys take a class start, and do not turn the page.
