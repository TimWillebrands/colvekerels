# Start a wave

Between waves the top panel reads "Golf N van 6" with what comes next and
"[G] Start golf". G starts the wave: spirits come down the road
toward the cheese market. During a wave G calls the next one early, which pays.

## Sub-features

- `wave-start`: G in phase `wacht` starts the wave (phase becomes `vloed`) and spirits appear.
- `wave-early`: G during a wave calls the next one early, for a bonus.
- `wave-leak`: a spirit that reaches the market takes lives (`lives` drops).
- `wave-clear`: when every spirit is gone the wave is beaten and coins left lying are swept up.
- `wave-log`: a match with waves leaves a file in `map/logboek/` of the proof, `"end":"verlaten"` when the scenario quits halfway
  (docs/maken.md, "What is kept of a match").
- `wave-rest`: then it is `eb`: the board counts down to the next wave, says what it brings and is red in the last five
  seconds. In an attack the same goes for the sorties of the nests, with a banner at the begin and the end of each.

## How to get to it (user POV)

- In oefenspel, after picking a class, press `G`.

## Driving it with drive.slarp

Preconditions:

- An oefenspel run with a class chosen.
- Proven scenarios: `scenarios/golf_starten.txt`; `scenarios/duinen_rust.txt` for the rest, in the first level of the campaign.

- **Before.** `state before`: `phase` is `wacht`, `mobs` is `0`.
- **Start.** `tap G`, `wait 6`, `state during`, `shot 01_wave`. `during.phase` is `vloed` and
  `during.mobs` is above 0.
- **Leak.** Do nothing for the whole wave (`wait 60`), then
  `state after`: `after.lives` is lower than `before.lives`. Not yet run.
- **Rest.** `drive.slarp duinen_rust`: the Rolslag stops the first sortie, `phase` becomes `eb`, `rest_left` falls and
  `coming` names the next one. Look at `04_rust` and `05_bijna`.
- **Proof.** `expect during phase != wacht`, `expect during mobs > 0`, and the screenshot.

## Gotchas

- G is ignored while the mouse is free, so it does nothing while the book is open to choose a class.
- Phase names are Dutch and come from the rules: `wacht` (waiting), `vloed` (wave running), `eb` (rest).
  Check `log.txt` for others before writing an `expect` on them.
- `mobs` also counts nests and sleepers in an attack; `walking` counts only who is on the way.
- Waves are long. For a cleared wave, use `until phase == wacht 180` and raise `VERIFY_LIMIT` when the
  computer is busy.
