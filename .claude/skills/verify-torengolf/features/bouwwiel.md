# Choose what to build: the build wheel

The player holds Q and the build wheel opens on the crosshair: the groups
(Torens, Basis, Glijbanen, Navigatie) lie on a parchment disc around a red seal
that says "Niets", and the kinds of the group pointed at fan out beyond the
disc as cards with name, number key, price (red when the purse is short) or the
way to unlock it, key 1 on the left (on top for the groups at the sides).
Steering the mouse moves a needle, letting go of Q takes up the kind it points
at. Right of the build wheel one block of text names the kind under the needle
and its price, says in red "Te weinig duiten" or how the guild unlocks it,
gives its description, and says what letting go of Q does now; with nothing
pointed at it names the group and its number keys. The wave board and the hand
panel step away while the build wheel is open. The build wheel is the one way
to choose what to build. The hand panel at the bottom shows what was chosen:
picture, name, price (red, with what is missing, when the purse is short), how
to place it and how to put it away. With empty hands it shows the stroke:
name, hint, "Slagvaardig" or how long the club still rests, the other strokes
with their number keys, and the key of the build wheel. ("The wheel" here is the build wheel; the mouse wheel turns a
ghost, see bouwsels.md.)

## Sub-features

- `wheel-pick`: hold Q, steer, let go: the kind pointed at is in hand, the ghost shows.
- `wheel-still`: while the wheel is open the view does not turn and no stroke, blast or placement
  goes off; a stroke being wound up is put down (no stroke is swung). Tab, C and G do nothing
  until it closes.
- `wheel-nothing`: letting go on the seal, right mouse or Esc chooses nothing. The seal is the
  first 80 px of mouse travel, so a twitch while pressing Q chooses nothing.
- `wheel-text`: the text block beside the wheel says what letting go does: "Laat Q los om te
  kiezen, of druk N", "niets, het is nog op slot", "je bergt op wat je vasthebt" (a tap) or "niets".
- `wheel-click`: left mouse takes the kind pointed at at once.
- `wheel-locked`: a locked kind shows a lock and how the guild unlocks it; choosing it is refused
  ("Nog op slot").
- `keys-put-away`: a short tap of Q puts away what is in hand; with empty hands it does nothing.
- `keys-kind`: with the wheel open a number key takes that kind of the group it shows. With the
  wheel closed the number keys choose no building (they are the stroke's).
- `hand-panel`: the panel at the bottom shows the kind in hand, or else the stroke. All its states
  (resting, purse short, no stroke service) are walked through by `tests/scherm_nep.gd`.

## How to get to it (user POV)

- In oefenspel, after picking a class (the mouse must be captured), hold `Q`.
- Move the mouse toward a group, on toward one of its cards, and let go.
- Or steer to a group and press the number on the card. The wheel opens on the group of the kind
  taken last, so for the same kind again `Q` and its number are enough.

## Driving it with drive.slarp

Preconditions:

- An oefenspel run with a class chosen (`tap 1`).
- Proven scenario: `scenarios/bouwwiel.txt`, also with `VERIFY_SIZE=1280x720`. A group of ten:
  `scenarios/bouwwiel_zes.txt`, whose `# args:` line adds a stand-in (`zes_torens.gd`) with three
  more towers that build nothing.
- Other scenarios take their pieces the same ways: `vlonders_bouwen` and `tokkelen_en_springen`
  with the mouse, the rest with a number: `down Q`, `look 88 121` (Basis), `tap 1`, `up Q`.

- **Open.** `down Q`, `wait 0.4`, `state open`, `shot`: `wheel_open` true, `wheel_hover` `""`.
- **Steer.** `look DX DY` moves the needle; 320 px is the way out to the ring of kinds, and from
  80 px (the seal's edge) a kind is pointed at. The five groups lie clockwise from
  the top, 72 degrees each: `look 0 -200` is Torens, `look 190 -62` Aanvoer, `look 118 162` Basis,
  `look -118 162` Glijbanen, `look -190 -62` Navigatie. `state`: `wheel_group`
  and `wheel_hover` name what is pointed at; `view_yaw` and `view_pitch` equal the ones before.
- **Along a fan.** From 192 px out (`kinds_from` 0.6) the pointer holds on to its group, so steer
  toward the group first, then out and along: `look -143 -46`, `look 43 -200` is Navigatie's first
  card (Tokkelbaan, on top of its fan). One motion straight to a card outside its group's part
  lands in the neighbouring group.
- **Let go.** `up Q`, `wait 0.4`, `state`: `wheel_open` false, `structure_selected` or
  `tower_selected` is the kind, `build_group` its group. Then `click left` builds as before.
- **Nothing.** `mouse right down` with the wheel open: `wheel_open` false, nothing selected,
  `blast_charges` unchanged. Follow with `mouse right up` and `up Q`.
- **Keys.** `down Q`, `look 88 121`, `tap 1`, `up Q`: the vlonder. `hold Q 0.05` is a tap: nothing
  is selected any more.
- **Slips.** With the wheel open `tap TAB`, `tap C`, `tap G`: `wheel_open` still true, `book_open`
  false, `phase` unchanged. A wind-up put down by the wheel: `strokes` unchanged.
- **Proof.** The screenshots of the open wheel and the `expect` lines on `wheel_hover`,
  `structures`, `structure_spots` and `towers`.

## Gotchas

- A tap is a press shorter than 0.25 s without steering. `tap Q` holds the key for three frames,
  which under Xvfb can be longer than that; use `hold Q 0.05`.
- Which card a direction points at follows the kinds there are: a group with one kind has its
  card straight out, the seven towers stand 30 degrees apart (`look 0 -150`, then
  `look -200 130` is the first of them). A new kind in a group moves the others. On the bottom and the left the fan runs against
  the clock, so key 1 is on the left or on top there too.
- Steering adds up from the middle and stops at the ring; `look` twice moves twice.
- Aim before opening the wheel: the ghost appears where the crosshair was.
- One `aim` lands on its spot at every window size: the view turns by screen pixels, not by the
  stretched canvas's (it used to turn 1.2 times too far at 1600x900 and 1.5 times at 1280x720).
- After `walkto` the kolver slides on in the way it was going, one to two metres and further when
  the machine is busy. Leave that room: from x 46 on the square's north edge the lantern post
  hides the tower spot at (48, 3.5), so the scenario walks to x 42.5; and a second `walkto` to the
  same point can end on the spot the deck should take.
