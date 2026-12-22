# Choose what to build: the build wheel

The player holds Q and a wheel opens over the crosshair: the groups (Torens,
Basis, Glijbanen, Navigatie) lie on a parchment disc around a red seal that
says "Niets", and the kinds of the group pointed at fan out beyond the disc as
cards with name, number key, price (red when the purse is short) or the way to
unlock it. Steering the mouse moves a needle, letting go of Q takes up the
kind it points at. The build bar at the bottom shows one group, the current
one, with the number keys that take its kinds, and says how to open the wheel.

## Sub-features

- `wheel-pick`: hold Q, steer, let go: the kind pointed at is in hand, the ghost shows.
- `wheel-still`: while the wheel is open the view does not turn and no stroke, blast or placement
  goes off; a stroke being wound up is put down.
- `wheel-nothing`: letting go on the seal, right mouse or Esc chooses nothing.
- `wheel-click`: left mouse takes the kind pointed at at once.
- `wheel-locked`: a locked kind shows a lock and how the guild unlocks it; choosing it is refused
  ("Nog op slot").
- `keys-group`: a short tap of Q steps the build bar to the next group.
- `keys-kind`: a number key takes that kind of the current group (of the group the wheel shows
  while it is open); the same key again puts it away.

## How to get to it (user POV)

- In kaasmarkt, after picking a class (the mouse must be captured), hold `Q`.
- Move the mouse toward a group, on toward one of its cards, and let go.
- Without the mouse: tap `Q` until the bar shows the group, then press the number on the kind.

## Driving it with drive.sh

Preconditions:

- A kaasmarkt run with a class chosen (`tap 1`).
- Proven scenario: `scenarios/bouwwiel.txt`, also with `VERIFY_SIZE=1280x720`.

- **Open.** `down Q`, `wait 0.4`, `state open`, `shot`: `wheel_open` true, `wheel_hover` `""`.
- **Steer.** `look DX DY` moves the needle; 280 px is the way out to the ring of kinds, and from
  48 px (the seal's edge) a kind is pointed at. With four groups: `look 200 0` is Basis,
  `look 0 -200` Torens, `look 0 200` Glijbanen, `look -200 0` Navigatie. `state`: `wheel_group`
  and `wheel_hover` name what is pointed at; `view_yaw` and `view_pitch` equal the ones before.
- **Let go.** `up Q`, `wait 0.4`, `state`: `wheel_open` false, `structure_selected` or
  `tower_selected` is the kind, `build_group` its group. Then `click left` builds as before.
- **Nothing.** `mouse right down` with the wheel open: `wheel_open` false, nothing selected,
  `blast_charges` unchanged. Follow with `mouse right up` and `up Q`.
- **Keys.** `hold Q 0.05` is a tap: `build_group` is the next group. `tap 1`: its first kind.
- **Proof.** The screenshots of the open wheel and the `expect` lines on `wheel_hover`,
  `structures`, `structure_spots` and `towers`.

## Gotchas

- A tap is a press shorter than 0.25 s without steering. `tap Q` holds the key for three frames,
  which under Xvfb can be longer than that; use `hold Q 0.05`.
- Which card a direction points at follows the kinds there are: a group with one kind has its
  card straight out, three kinds stand 30 degrees apart (`look -100 -173` is the first of three
  on top). A new kind in a group moves the others.
- Steering adds up from the middle and stops at the ring; `look` twice moves twice.
- Aim before opening the wheel: the ghost appears where the crosshair was.
- One `aim` lands on its spot at every window size: the view turns by screen pixels, not by the
  stretched canvas's (it used to turn 1.2 times too far at 1600x900 and 1.5 times at 1280x720).
- After `walkto` the kolver slides on in the way it was going, one to two metres and further when
  the machine is busy. Leave that room: from x 46 on the square's north edge the lantern post
  hides the tower spot at (48, 3.5), so the scenario walks to x 42.5; and a second `walkto` to the
  same point can end on the spot the deck should take.
