# Choose a class

A class is chosen in the growth web, the same web the player grows on later.
At the start of an oefenspel match the book opens by itself in choose mode:
the left page is the web with the class starts in colour and numbered
(1 Mepper, 2 Bezweerder, 3 Hardrijder, 4 Bouwkundige, 5 Foerier, 6 Ratelaar), the rest of the web grey; the right
page shows the class of the start the pointer or keyboard is on (picture,
name, motto, what it gives, the start's own bonus, a "Word ..." button). The
line under the title says "Kies waar je begint" and names the classes.
Taking a start gives that class, closes the book and captures the mouse; a
toast says "Je bent nu bouwkundige." A Ratelaar has the Ratelslag
in hand at once (`stroke` is `ratel`, key 4).

Between waves C opens the book in choose mode again (in a level with a guild
table only at the table, see [The book](./boek.md)). A change gives every web
point back and drops the nodes taken, so when there are any, the first take
only asks (the right page says what is lost, the button reads "Ja, word
..."); the second take of the same start makes the change. With nothing
taken yet one take is enough.

## Sub-features

- `class-start`: the book opens by itself in choose mode while the player has no class.
- `class-key`: 1 to 6 takes the matching start.
- `class-click`: clicking a start (or the "Word ..." button) takes it.
- `class-keyboard`: the arrow keys walk between the starts, Enter takes one.
- `class-change`: C opens choose mode between waves; Esc keeps the current class.
- `class-confirm`: with nodes taken, a change needs a second take of the same start.
- `class-refund`: after a change the player holds only the new start, and the points are back.

## How to get to it (user POV)

- Start an oefenspel match: the book is already open on the web.
- Press `1` to `6`, or click a coloured start.
- Between waves, press `C`; in a level with a guild table, at the table.

## Driving it with drive.slarp

Preconditions:

- An oefenspel run (no `--ruleset`), at the start.

Proven scenarios: `scenarios/ambacht_kiezen.txt` (click) and
`scenarios/ambacht_wisselen.txt` (key 1, then C, ask, confirm). Both passed
on 2026-12-20. `scenarios/ratelaar.txt` picks the Ratelaar and holds its stroke
on a spirit; it passed on 2026-12-28.

- **Choose mode is open.** `wait 3`, `state start`, `shot 01_kiezen`. `start.class` is `""`,
  `start.book_open` and `start.book_choosing` are `true`, `start.mouse_captured` is `false`.
- **Pick by click.** `point web tekentafel` (the Bouwkundige's start; `eerste_klap` is the
  Mepper's, `ijsbaan` the Hardrijder's, `knikkerzak` the Ratelaar's), `click left`, `wait 1`, `state gekozen`:
  `class` is `bouwkundige`, `book_open` is `false`, `web_held` is 1.
- **Pick by key.** `tap 1` gives `mepper` (`tap 2` `bouwkundige`, `tap 3` `hardrijder`, `tap 4` `ratelaar`).
- **Change between waves.** Take a node first (`tap TAB`, `tap RIGHT`, `tap ENTER`, `tap ESC`).
  `tap C`: `book_choosing` is `true`. `tap 2`: still `mepper`, book still open. `tap 2` again:
  `bouwkundige`, book closed, `web_held` 1, `points` back to 1.

## Gotchas

- `point web ID` reads where the map draws the node; it needs the book open.
- During a wave the classes module refuses a change (`can_change()`); C then says so in a red
  toast and the book stays shut.
- Choose mode frees the mouse. Any step that needs a captured mouse fails silently until a class
  is chosen or the book is closed.
- Two drive.slarp runs started in the same second can share an X display and kill each other
  ("X connection to :99 broken"). Start them a few seconds apart.
