# Build and sell a tower

The player picks a tower with 1, 2 or 3. A ghost of the tower follows the
crosshair, white or green where it may stand and red where it may not, with
the reason in a red toast. Left mouse builds it and spends its cost; X sells
the tower in the crosshair and gives part of the cost back.

## Sub-features

- `tower-select`: 1/2/3 picks a tower and shows the ghost and the build bar; the same key again
  or right mouse leaves build mode.
- `tower-refuse`: the ghost turns red with a reason (on the market square, against a house, on a
  steep bank, on yourself).
- `tower-build`: left mouse on a free spot builds; coins drop by the cost.
- `tower-sell`: X on a built tower removes it and refunds part of the cost.
- `tower-locked`: Windmolen (2) and IJspegeltoren (3) are locked until bought in the guild tree.

## How to get to it (user POV)

- In kaasmarkt, after picking a class, press `1` (Pijltoren, 75 coins).
- Aim at open ground beside the road, outside the market, and click left.
- Look at a built tower and press `X`.

## Driving it with drive.sh

Preconditions:

- A kaasmarkt run with 150 coins and a class chosen (`tap 1`).
- Proven scenario: `scenarios/toren_bouwen.txt`.

- **Walk to open ground.** `walkto 27 10`, `walkto 20 10`, `walkto 6 -4`. Each prints `arrived`
  in `log.txt`.
- **Select.** `face 6 -14`, `look 0 70`, `tap 1`, `wait 0.5`, `state selected`, `shot 02_ghost`.
  `selected.tower_selected` is `pijltoren` and the screenshot shows the ghost and
  "Pijltoren bouwen · LMB plaatsen, RMB terug".
- **Build.** `click left`, `wait 5`, `state built`, `shot 03_built`. `built.towers` is `1`,
  `built.coins` is `75` (150 − 75), `built.tower_selected` is `""`.
- **Sell.** `tap X`, `wait 1.5`, `state sold`, `shot 04_sold`. `sold.towers` is `0` and
  `sold.coins` is higher than `built.coins` (128 at the current refund).
- **Refused spot.** From the start position (on the market square), `tap 1`, `click left`,
  `state refused`: `towers` is `0` and `coins` is unchanged; the shot shows the red ghost.
- **Proof.** The four screenshots and `expect` lines on `towers` and `coins`.

## Gotchas

- Building ends build mode by itself. Pressing `1` again to "leave" it turns build mode back on,
  and then X does nothing.
- Looking too far down puts the ghost on the kolver: "Er staat iemand in de weg". `look 0 70`
  after `face` puts it about 5 m ahead.
- Everything within 10.5 m of (38, 11) is the market square, where nothing may be built. The
  start position is inside it.
- Seen once: a tower could be built over the water of the ditch south of the market (near
  x 26, z 25), with a green ghost. That may be a bug in the placement rules. Do not use it as a
  build spot in a scenario.
- Coin amounts follow the scene numbers (`start_coins`, tower `cost`, `sell_refund`). Compare
  with another snapshot (`< start.coins`), not fixed numbers.
