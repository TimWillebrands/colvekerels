# Adaptive music outside the game

This bundle turns a score and game state into timed notes. The Slarp
conductor runs in WebAssembly. The JavaScript player loads score pages,
returns control changes and handles beat-aligned stingers. Bring an audio
backend and a bank of instruments keyed by the score's voice names.

From the bundle directory, try a short performance in Node.

```sh
node --input-type=module <<'JS'
import {readFileSync} from "node:fs"
import {createPlayer} from "./player.mjs"

const music = await createPlayer(readFileSync("music.wasm"),
                                 JSON.parse(readFileSync("zomeravond.json")))
for (let i = 0; i < 16; ++i) {
  const bar = music.bar({progress: i / 16, pressure: i / 16, rest: i < 3 ? 1 : 0})
  console.log(bar.phrase, bar.index, bar.tempo, bar.notes.length)
}
JS
```

For a browser, import `createPlayer` from `./player.mjs` and pass the
WASM bytes and parsed score. A compiled WebAssembly.Module can be shared.
Each player has its own state. The exported arrangements are adaptations
of the Colvekerels scores. Keep the two license files with the bundle.

## Host contract

- `createPlayer` starts at progress zero. `play(progress, {leaveEvery: 4, linger: false})`
  restarts the score in the act at that progress. Invalid scores reject
  loading. Use the version 1 scores produced by the exporter.
- Call `bar({progress, pressure, rest})` once before each bar. Values run
  from 0 to 1. Rest from 0.5 selects lull phrases when available. Optional
  `seconds` and `target` give the countdown to the next wave and progress at
  its start. Omit either for unknown. An invalid cue throws a RangeError and
  leaves the bar unconsumed.
- The result gives zero-based act and index, phrase name, tempo in BPM,
  beats, active part indices, axes, controls and notes. A note carries
  `{voice, midi, pitch, written, tick, duration, velocity}`. Times are in
  ticks at 96 per beat, relative to this bar. `midi` and `written` are what
  the page says: draw those, and match a release to its attack by `midi`.
  `pitch` and `tick` are what the player makes of it: play those. Both can
  lie between two whole numbers, and `tick` can be below zero, up to 45
  milliseconds before the bar line. So open a bar that long before it
  begins. A duration can cross a bar line. Release the previous attack when
  the same voice and pitch retrigger. Cancel its old release. At one tick,
  process releases before attacks.
- Each bar gives the current set of controls. Release controls that dropped
  out and apply the remaining values in order. A blank instrument is a
  global effect. Convert delay in beats to seconds at the current tempo.
- `sting(id)` queues one response per id for the next beat. Call
  `beat(i)` at every beat starting at zero, after opening its bar.
  It returns extra notes relative to the same bar. Unknown ids return false.
- `feel(amount)` sets how human the players are from the next bar: 0 plays every
  note as written, 1 as the score means it, 2 twice as loose.
- `mute(partIndex, true)` silences that part on subsequent bars.
  `finish(won)` requests an ending. A null bar means playback has ended.
  `stop()` interrupts the player. The host must cancel scheduled audio on
  stop or restart.
- Identical inputs replay deterministically. Probability and what the players do
  to time, loudness and pitch come from the same Slarp in the game and in JavaScript.
  This JavaScript player handles one performance. Timing audio samples and distributing a
  multiplayer score remain host responsibilities.

## Rebuild in Colvekerels

The game and the browser use the same rules, [slarp/muziek/](../../slarp/muziek),
adapted from the Slarp adaptive-music module. The conductor of the game around
them is in [slarp/kapel/](../../slarp/kapel). After a change, run from the
repository root:

```sh
tools/muziek/build.slarp
```

It needs Node, and builds the libraries of the game when they are older than
`slarp/`. It writes the browser module to `build/muziek/music.wasm`, exports
five scores and compares both players. See [web/README.md](web/README.md) to
build the room. Its steps also run by themselves:

- `exporteer.slarp ID OUT.json` writes a track of `wereld/stukken/` as a score.
  The conductor of the game makes the notes for it.
- `referentie.slarp FOLDER live|straight ID ...` has that conductor play tracks
  through a match, without sound, and writes every note.
- `check.mjs` gives the player in JavaScript the same match and compares.

Each player owns a Slarp session. The game submits a bar's candidate notes
together. A rejected row discards the batch before the conductor queues any
of its notes.

The check first plays each score with normal variation and then with
timing jitter, velocity variation and random omissions disabled. Compare
the captures under `build/muziek-checks` when changing the adapter.
Both hosts should agree on act, phrase, bar, active parts, axes, tempo,
note events and stingers. The browser exporter handles word probabilities
and pattern cycles up to 64 turns. It rejects random groups and random
stingers. The game evaluates those live.

## In the game

`slarp/kapel/muziekstuk.slarp` reads a track into the tables used by both
hosts. A rejected table leaves the orchestra stopped. The game keeps the
live player in `slarp/kapel/dirigent.slarp`. A guest supplies the host's bar, round,
tempo and axes to `follow` and then restores the active parts with
`follow_layer`. (In the browser every name starts with `music_`.) The host bar number seeds the random draws. Guest
clock correction changes only the playback speed. An interrupted or
failed performance drops its instance. Restarting creates a new one.

Run `tests/alles.slarp kapel muziek` for the checks of the scores, the clock,
a follower that loses sheets, a match with music and the music room.
