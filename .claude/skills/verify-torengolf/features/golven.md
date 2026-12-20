# Start a wave

Between waves the top panel reads "Golf N van 6" with what comes next and
"[G] Laat de eerste golf komen". G starts the wave: spirits come down the road
toward the cheese market. During a wave G calls the next one early, which pays.

## Sub-features

- `wave-start`: G in phase `wacht` starts the wave (phase becomes `vloed`) and spirits appear.
- `wave-early`: G during a wave calls the next one early, for a bonus.
- `wave-leak`: a spirit that reaches the market takes cheeses (`cheeses` drops).
- `wave-clear`: when every spirit is gone the wave is beaten and coins left lying are swept up.

## How to get to it (user POV)

- In kaasmarkt, after picking a class, press `G`.

## Driving it with drive.sh

Preconditions:

- A kaasmarkt run with a class chosen.
- Proven scenario: `scenarios/golf_starten.txt`.

- **Before.** `state before`: `phase` is `wacht`, `mobs` is `0`.
- **Start.** `tap G`, `wait 6`, `state during`, `shot 01_wave`. `during.phase` is `vloed` and
  `during.mobs` is above 0.
- **Leak.** Do nothing for the whole wave (`wait 60`, set `VERIFY_TIMEOUT=180`), then
  `state after`: `after.cheeses` is lower than `before.cheeses`. Not yet run.
- **Proof.** `expect during phase != wacht`, `expect during mobs > 0`, and the screenshot.

## Gotchas

- G is ignored while the mouse is free, so it does nothing while the book is open to choose a class.
- Phase names are Dutch and come from the module: `wacht` (waiting), `vloed` (wave running).
  Check `log.txt` for others before writing an `expect` on them.
- Waves are long. For a cleared wave, raise `VERIFY_TIMEOUT` and expect several minutes.
