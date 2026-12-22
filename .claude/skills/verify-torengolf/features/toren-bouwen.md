# Build and sell a tower

The player picks a tower from the group Torens: on the build wheel (hold Q,
steer up, let go) or with its number keys while the build bar shows Torens,
which it does at the start (1 Pijltoren, 2 Windmolen, 3 IJspegeltoren). A ghost of the tower follows the
crosshair, white or green where it may stand and red where it may not, with
the reason in a red toast. Left mouse builds it and spends its cost; X sells
the tower in the crosshair and gives part of the cost back.

## Sub-features

- `tower-select`: with the build bar on Torens, 1/2/3 picks a tower and shows the ghost; the same
  key again or right mouse leaves build mode. See bouwwiel.md for the build wheel.
- `tower-refuse`: the ghost turns red with a reason (on the market square, against a house, on a
  steep bank, on yourself).
- `tower-build`: left mouse on a free spot builds; coins drop by the cost.
- `tower-joins-deck`: with an aim near a free edge of a deck (or any free "rand" socket) the ghost
  stands flush against it, its own side on the deck's edge, turned with it; away from sockets it
  is placed freely, facing the builder. The host judges the build from kind, place and turn
  alone. Proven in `tests/bouwsels_module.gd` (`_tower_joins`) and `scenarios/toren_aan_vlonder.txt`.
- `tower-sides`: a built tower offers an edge on each side for decks (`bouwsels.md`,
  `piece-tower-side`, `scenarios/vlonder_aan_toren.txt`).
- `tower-sell`: X on a built tower removes it and refunds part of the cost.
- `tower-locked`: Windmolen (2) and IJspegeltoren (3) are locked until bought in the guild tree.

## How to get to it (user POV)

- In kaasmarkt, after picking a class, press `1` (Pijltoren, 75 coins): the build bar starts on
  Torens. Once it shows another group, tap `Q` until it is back, or hold `Q` and steer up.
- Towers keep out of the no-build circle in the market's middle and off the road. On the square,
  the firm east edge outside the circle takes one; across the brook, decks get you there (see
  `bouwsels.md`, `uitbouwen.txt`).
- Look at a built tower and press `X`.

## Driving it with drive.sh

Preconditions:

- A kaasmarkt run with 150 coins and a class chosen (`tap 1`).
- Proven scenario: `scenarios/toren_bouwen.txt`. It stays on the square: no bog.

- **Walk.** `walkto 33.5 1.6`, `walkto 44.5 1.6`: along the north edge of the square, past the
  barrels and north of the stalls.
- **Refused spot.** `tap 1`, `aim 39 0 9`, `state verbod`, `shot 02_verbod`: red ghost, "Hier mag
  niet gebouwd worden". `click left`, `state geweigerd`: `towers` 0, `coins` unchanged.
- **Build.** `aim 48 0 3.5`, `click left`, `wait 5`, `state built`: `towers` 1, `coins` below
  `start.coins`, `tower_selected` `""`.
- **Sell.** `tap X`, `wait 1.5`, `state sold`: `towers` 0 and `coins` above `built.coins`.
- **Proof.** The screenshots and `expect` lines on `towers` and `coins`.
- **A deck against it.** `scenarios/vlonder_aan_toren.txt` builds the tower at the same spot and
  lays a deck against its north side (see `bouwsels.md`).

## Gotchas

- Building ends build mode by itself. Pressing `1` again to "leave" it turns build mode back on,
  and then X does nothing.
- X sells only within `sell_reach` (9 m) of the kolver; building reaches 14 m. A tower built across
  the brook from the square's edge is too far to sell from the square.
- Everything within 10.5 m of (38, 11) is the market's no-build circle for towers. Decks may stand
  there.
- Towers can be built in the brook's bed west of the square (around x 28, z -1 to 5) with a green
  ghost. That looks like a gap in the placement rules. Do not use it as a build spot in a scenario.
- A tower checks its `Vorm` (turned with it, 0.05 m smaller) for what stands in the way, so
  where a box tower may stand depends a little on which way it faces; it faces the builder.
- Coin amounts follow the scene numbers (`start_coins`, tower `cost`, `sell_refund`). Compare
  with another snapshot (`< start.coins`), not fixed numbers.
