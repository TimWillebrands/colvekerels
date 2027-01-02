# Build and sell a tower

The player picks a tower from the group Torens on the build wheel: hold Q,
steer up to its card and let go, or press its number (1 Pijltoren, 2 Windmolen, 3 IJspegeltoren, 4 Vuurbaak, 5 Donderbus, 6 Blijde, 7 Weerlicht, 8 Vlieger). A ghost of the tower follows the
crosshair, white or green where it may stand and red where it may not, with
the reason in a red toast. Left mouse builds it and spends its cost; X sells
the tower in the crosshair and gives part of the cost back.

## Sub-features

- `tower-select`: with the build wheel on Torens, letting go on a card or 1/2/3 picks a tower and
  shows the ghost; right mouse or a short tap of Q leaves build mode. See bouwwiel.md.
- `tower-refuse`: the ghost turns red with a reason (on the market square, against a house, on a
  steep bank, on yourself).
- `tower-build`: left mouse on a free spot builds; coins drop by the cost.
- `tower-joins-deck`: with an aim near a free edge of a deck (or any free "rand" socket) the ghost
  stands flush against it, its own side on the deck's edge, turned with it; away from sockets it
  is placed freely, facing the builder. The host judges the build from kind, place and turn
  alone. Proven in `scenarios/toren_aan_vlonder.txt`.
- `tower-sides`: a built tower offers an edge on each side for decks (`bouwsels.md`,
  `piece-tower-side`, `scenarios/vlonder_aan_toren.txt`).
- `tower-on-deck`: a look at the middle of a deck puts a tower on it, in the middle and square with the
  boards, however high the deck is. That deck cannot be taken away before the tower. Proven in
  `scenarios/torentop.txt`.
- `tower-sell`: X on a built tower removes it and refunds part of the cost.
- `tower-locked`: every tower but the Pijltoren is locked until bought in the guild tree. All of
  the first three can be bought in one match; 5 to 8 need two others first (`boek.md`, `book-fusion`).

## How to get to it (user POV)

- In oefenspel, after picking a class, hold `Q`, steer up and press `1` (Pijltoren, 75
  coins).
- Towers keep out of the no-build circle in the market's middle and off the road. On the square,
  the firm east edge outside the circle takes one; across the brook, decks get you there (see
  `bouwsels.md`, `uitbouwen.txt`).
- Look at a built tower and press `X`.

## Driving it with drive.slarp

Preconditions:

- An oefenspel run with 150 coins and a class chosen (`tap 1`).
- Proven scenario: `scenarios/toren_bouwen.txt`. It stays on the square: no bog.

- **Walk.** `walkto 33.5 1.6`, `walkto 44.5 1.6`: along the north edge of the square, past the
  barrels and north of the stalls.
- **Refused spot.** `down Q`, `look 0 -150`, `tap 1`, `up Q`, `aim 39 0 9`, `state verbod`, `shot 02_verbod`: red ghost, "Hier mag
  niet gebouwd worden". `click left`, `state geweigerd`: `towers` 0, `coins` unchanged.
- **Build.** `aim 48 0 3.5`, `click left`, `wait 5`, `state built`: `towers` 1, `coins` below
  `start.coins`, `tower_selected` `""`.
- **Sell.** `tap X`, `wait 1.5`, `state sold`: `towers` 0 and `coins` above `built.coins`.
- **Proof.** The screenshots and `expect` lines on `towers` and `coins`.
- **A deck against it.** `scenarios/vlonder_aan_toren.txt` builds the tower at the same spot and
  lays a deck against its north side (see `bouwsels.md`).

## Gotchas

- Building ends build mode by itself. With a tower in hand X does nothing.
- X sells only within `sell_reach` (9 m) of the kolver; building reaches 14 m. A tower built across
  the brook from the square's edge is too far to sell from the square.
- Everything within 10.5 m of (38, 11) is the market's no-build circle for towers. Decks may stand
  there.
- Towers can be built in the brook's bed west of the square (around x 28, z -1 to 5) with a green
  ghost. That looks like a gap in the placement rules. Do not use it as a build spot in a scenario.
- A tower checks its solid shape (turned with it, 0.05 m smaller) for what stands in the way, so
  where a box tower may stand depends a little on which way it faces; it faces the builder.
- Coin amounts follow the documents (`start_coins`, tower `cost`, `sell_refund`). Compare
  with another snapshot (`< start.coins`), not fixed numbers.
