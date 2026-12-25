# The hat rack

Every kolver wears a silly hat, and no two players wear the same one. K opens
"De kapstok" anywhere in a level: a strip along the bottom with one card per
hat, while the player's own kolver above it turns to face them and the view
comes nearer. The card of the hat they wear is gold and says "Op je hoofd", a
free one says "Vrij", one another player wears is grey and says "Bezet". Taking
a free hat puts it on at once; a taken one is refused with "Die hoed draagt al
iemand." on the strip. The button "Ander gezicht" gives the doll another face,
which shows once a node of the web is taken (until then the doll is a blank; the strip says so). K or
Esc closes the rack, turns the kolver back and captures the mouse. Once per
match a line above the hand panel says "K: kies je hoed bij de kapstok", when
no screen is open.

## Sub-features

- `rack-tell`: the line on the HUD, once per match, after the book of the start has closed.
- `rack-open`: K opens it, frees the mouse, turns the kolver and brings the view nearer.
- `rack-key`: 1 to 9 take the matching hat.
- `rack-click`: a click on a card takes it.
- `rack-keyboard`: the arrow keys and Tab walk along the cards and the button, Enter takes one.
- `rack-taken`: a hat another player wears is refused.
- `rack-face`: "Ander gezicht" gives another face.
- `rack-close`: K or Esc closes it; the view and the mouse are the game's again.
- `rack-none`: without hats K opens nothing and says "Er zijn geen hoeden in dit spel."

## How to get to it (user POV)

- Press `K` anywhere, table or not, also while a wave runs. Not while the build wheel is open
  and not over the end screen.

## Driving it with drive.sh

Preconditions:

- A ruleset with the hoeden module (kaasmarkt, warande, proefbaan and speelgoed have it). In
  kaasmarkt a class is chosen first (`tap 1`), so that the book is out of the way.

Proven scenario: `scenarios/hoed_kiezen.txt`.

- **The line.** `tap 1`, `wait 0.5`, `shot 00_regel` shows it above the hand panel.
- **Open.** `tap K`, `wait 1`, `state open`: `rack_open` is `true`, `mouse_captured` is `false`,
  `view_zoom` is 1.6. The screenshot shows the kolver from the front.
- **By number.** `tap 5`: `hat` becomes `kachelpijp`, the fifth card.
- **By click.** `point control Hoed_theepot`, `click left`: `hat` is `theepot`.
- **By keyboard.** `tap LEFT`, `tap ENTER` takes the card to the left.
- **Another face.** `point control AnderGezicht`, `click left`: `face` changes, `hat` does not.
- **Close.** `tap ESC`, `wait 1`, `state closed`: `rack_open` is `false`, `mouse_captured` is
  `true`, `view_zoom` is 1.

## Gotchas

- Runs are solo, so no hat is ever taken by another player. `rack-taken` and `rack-none` are
  checked with stand-ins in `tests/scherm_nep.gd` (`tests/alles.sh scherm`).
- The doll of a player who took no node has no eyes or mouth: a screenshot cannot show another face there, only
  the `face` key can. `tests/scherm_echt.gd` photographs the rack with a grown doll.
- `drive.sh` runs without a file for the hat (`--hoeden-bestand=geen`), so a run starts with the
  first hat of the module's list.
- While the rack is open the HUD is hidden; what it would have said stands on the strip.
