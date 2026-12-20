# Build decks and other pieces

The player picks a piece with 4, 5, 6 or 7: a see-through ghost of it glides to
where it would go, green with "Vlonder · 5 duiten" where it may stand, red with
the reason where not, and a small light shows the socket it would join. Aimed
at a deck's edge the next deck lies flush against it; aimed at a deck's middle
it stacks one higher; on open ground it lands on a 2 m grid. Left mouse places
it, spends its cost and stays in build mode; right mouse leaves. X removes the
piece in the crosshair for half of what was paid. A kolver can walk from deck
to deck and jump onto a stacked one.

## Sub-features

- `piece-select`: 4/5/6/7 picks Vlonder, Glijbaan, Tokkelbaan, Springplank; the build bar shows
  them after the towers with key, cost and lock; the same key again or right mouse leaves.
- `piece-grid`: on open ground the ghost lands on the 2 m grid, turned from where the player faces;
  R turns it a quarter.
- `piece-edge`: aimed past a deck's edge the next deck lies flush against it.
- `piece-stack`: aimed at a deck's middle the next deck stands 1 m higher; R turns it.
- `piece-variant`: the wheel tries the other ways a piece fits (a ramp's low or high end on an edge).
- `piece-refuse`: red ghost with a reason: "Niet op de weg", "Hier mag niet gebouwd worden" (market
  square), "Daar staat iets in de weg", "Er staat iemand in de weg", "Te ver weg", "Te weinig
  duiten", "Nog op slot".
- `piece-zipline`: Tokkelbaan takes two clicks, one per pole; the rope shows between them; "Te
  kort", "Te lang", "Lijn geblokkeerd"; right mouse after the first pole steps back to it.
- `piece-remove`: X on a piece removes it and refunds half; "Er staat iets op" when a piece or a
  tower stands on it.
- `piece-walk`: decks carry a kolver; a hop gets onto the first one (its top is 0.5 m up).
- `piece-ride`: jumping under a zipline's rope (from a deck; the bog allows no jump) catches it; the
  rider hangs 2.5 m below it by a short strap, slides downhill, keeps its incoming speed, flies on
  past the far pole; Space jumps off, Ctrl lets go; the hint line says "Spring om de kabel te
  grijpen" under a rope and the keys while riding. With "tokkel.haak" W/S drive along it.
- `piece-launch`: walking or running into a launcher throws the kolver about 6 m up; under a rope it
  catches the rope on the way up. The board squashes and springs back; a dust puff and a boing.

## How to get to it (user POV)

- In kaasmarkt, after picking a class, press `4` (Vlonder, 5 coins). The market square is a
  no-build circle and the road refuses pieces, so go to open ground first.
- Aim at the ground and click left; aim just past the deck's far edge and click again; aim at a
  deck's middle to stack.
- Look at a piece (outside build mode) and press `X`.

## Driving it with drive.sh

Riding and launching: `scenarios/tokkelen_en_springen.txt`, run with `--bouwsels-unlocked` (the
guild unlocks the zipline and the launcher only after a wave; the flag opens every piece). It
builds a deck, a zipline from the deck's top 14 to 16 m into the bog and a launcher against the
deck's north edge, runs from the deck into the launcher, rides the rope past the far pole, then
catches the rope again with a jump from a second deck. `riding` in a snapshot is the zipline the
kolver hangs from, or -1.

Preconditions:

- A kaasmarkt run with 150 coins and a class chosen (`tap 1`).
- Proven scenario: `scenarios/vlonders_bouwen.txt`.

- **Walk to open ground.** `walkto 27 10`, `walkto 20 10`, `walkto 6 -3`, `face 6 -14`.
- **Select.** `tap 4`, `aim 6 0 -6`, `state gekozen`, `shot 01_ghost`. `gekozen.structure_selected`
  is `vlonder`; the shot shows the green ghost on the grid cell at (6, -6).
- **A row.** `click left`, `aim 6 0.3 -7.6`, `click left`, `aim 6 0.3 -9.6`, `click left`,
  `state rij`. `rij.structures` is `3`, `rij.structure_top_y` is `0`; `structure_spots` lists
  decks at z -6, -8 and -10.
- **A stack.** `aim 6 0.5 -8`, `click left`, `state stapel`. `stapel.structures` is `4`,
  `stapel.structure_top_y` is `1`, coins below `start.coins`, still in build mode.
- **Leave and stand on it.** `click right`, `face 6 -6`, `down W`, `tap SPACE`, `wait 0.3`,
  `up W`, `state op_vlonder`. `op_vlonder.kolver_y` is `0.5`.
- **Proof.** `06_van_opzij.png` from (1, -8): three decks in a row and one on the middle one.

## Gotchas

- `aim` is not exact: the first aim after a click can land 0.8 m off, and even a second one can
  miss by about 1 m. Aim twice, and pick targets that tolerate it (a grid cell, a pole onto a
  deck's top); stacking a deck (within 0.4 m of the middle) and a zipline's far pole 20 m away
  are not reliable. `aim_hit` in a snapshot says where the build aim meets the world.
- From a 1.5 m eye the ground just past a deck is out of sight: an aim there lands on the deck's
  near edge. Place a piece beyond a deck from the other side, or from on top of the deck.
- The bog holds a kolver to about 0.5 m/s and allows no jump. Give `walkto` across the meadow
  30 s or more, and jump from a deck.

- Aim with `aim X Y Z`, not with `look`: `walkto` stops up to 0.8 m off, and a ghost on a 2 m
  grid then lands a whole cell elsewhere.
- Aiming at the middle of a deck stacks; within about 0.4 m of its middle the top socket is the
  nearest. From a low camera a look "just past the edge" grazes the deck's top: aim at a point
  0.3 m up and 0.6 m past the edge.
- Placing does not leave build mode (unlike towers). Right mouse or the same key leaves it; until
  then left mouse keeps building and X does nothing.
- The market square (within 10.5 m of (38, 11)) and the road refuse pieces; the start position
  is inside the square.
- Without a "progress" service that has `unlocked(id)` every piece is unlocked. With the guild's
  unlocks in, Tokkelbaan and Springplank show a lock in the bar until bought.
- Coin amounts follow the scenes (`cost` on each piece, `refund` on the module). Compare with
  another snapshot, not fixed numbers.
