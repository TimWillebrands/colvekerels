# Choose a class

A class is chosen in the growth web, the same web the player grows on later.
At the start of an oefenspel match the book opens by itself in choose mode:
the left page is the web with the class starts in colour and numbered
(with the clock from the top: 1 Mepper, 2 Bezweerder, 3 Bouwkundige, 4 Hardrijder, 5 Ratelaar, 6 Foerier), the rest of the web grey; the right
page shows the class of the start the pointer or keyboard is on (picture,
name, what it gives, the start's own bonus, a "Word ..." button). The
line under the title says "Kies een ambacht".
Taking a start gives that class, closes the book and catches the mouse; the
panel at the top right shows it. A Ratelaar has the Ratelslag
in hand at once (`stroke` is `ratel`, key 4).

Between waves C opens the book in choose mode again (in a level with a guild
table only at the table, see [The book](./boek.md)). A change gives every web
point back and drops the nodes taken, so when there are any, the first take
only asks (the right page says in red what is lost, the button reads "Wissel
bevestigen"); the second take of the same start makes the change. With nothing
taken yet one take is enough.

## Sub-features

- `class-none`: where no waves come, as in the hub, nobody is given a class: the panel says `Zonder ambacht` (`scenarios/zonder_ambacht.txt`).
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

- An oefenspel run (no `--ruleset`), at the start; for the change a level without a guild table.

Proven scenarios: `scenarios/ambacht_kiezen.txt` (click) and
`scenarios/ambacht_wisselen.txt` (key 1, then C, ask, confirm, on `oefenbaan`). `scenarios/ratelaar.txt` picks the
Ratelaar and holds its stroke on a spirit.

- **Choose mode is open.** `wait 3`, `state start`, `shot 01_kiezen`. `start.class` is `""`,
  `start.book_open` and `start.book_choosing` are `true`, `start.mouse_captured` is `false`.
- **Pick by click.** `point web tekentafel` (the Bouwkundige's start; `eerste_klap` is the
  Mepper's, `ijsbaan` the Hardrijder's, `knikkerzak` the Ratelaar's), `click left`, `wait 1`, `state gekozen`:
  `class` is `bouwkundige`, `book_open` is `false`, `web_held` is 1.
- **Pick by key.** `tap 1` gives `mepper` (`tap 2` `bezweerder`, `tap 3` `bouwkundige`, `tap 4` `hardrijder`, `tap 5` `ratelaar`, `tap 6` `foerier`).
- **Change between waves.** Take a node first (`tap TAB`, `tap RIGHT`, `tap ENTER`, `tap ESC`).
  `tap C`: `book_choosing` is `true`. `tap 3`: still `mepper`, book still open. `tap 3` again:
  `bouwkundige`, book closed, `web_held` 1, `points` back to 1.

## Gotchas

- `point web ID` reads where the map draws the node; it needs the book open.
- During a wave a class cannot be changed; C then says so in a red toast and the book stays shut.
- Choose mode frees the mouse. Any step that needs a caught mouse fails silently until a class
  is chosen or the book is closed.
