# Adaptive music outside Godot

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
  `{voice, midi, tick, duration, velocity}`. Both times are in ticks at 96 per
  beat, relative to this bar for the onset. A duration can cross a bar line.
  Release the previous attack when the same voice and pitch retrigger.
  Cancel its old release. At one tick, process releases before attacks.
- Each bar gives the current set of controls. Release controls that dropped
  out and apply the remaining values in order. A blank instrument is a
  global effect. Convert delay in beats to seconds at the current tempo.
- `sting(id)` queues one response per id for the next beat. Call
  `beat(i)` at every beat starting at zero, after opening its bar.
  It returns extra notes relative to the same bar. Unknown ids return false.
- `mute(partIndex, true)` silences that part on subsequent bars.
  `finish(won)` requests an ending. A null bar means playback has ended.
  `stop()` interrupts the player. The host must cancel scheduled audio on
  stop or restart.
- Identical inputs replay deterministically. Probability, timing jitter and
  velocity variation use the same Slarp draws in Godot and JavaScript.
  This JavaScript player handles one performance. Timing audio samples and distributing a
  multiplayer score remain host responsibilities.

## Rebuild in Colvekerels

Godot loads the native GDExtension in `addons/slarp-music/`. The repository
includes libraries for macOS (Apple Silicon and Intel), Linux and Windows
(x86-64). Run `godot --headless --import` after cloning. Playing the game
requires no compiler, Node or browser runtime.

Both players use [slarp/](slarp/), adapted from the Slarp adaptive-music
module. Rebuild the desktop libraries after changing the Slarp source or
[native bridge](native/bridge.cpp). On macOS with Xcode command line tools,
Godot 4.8, LLVM with MLIR (tested with 23), Zig (tested with 0.17) and Slarp,
run these commands from the repository root.

```sh
export SLARP=../worktrees/slarp-wasm/slarp  # or the path to your compiler
tools/muziek/native/build.sh
godot --headless --import
tools/muziek/build.sh
```

The native build takes the GDExtension header from Godot and lowers
`slarp mlir` through LLVM for each target. Set `LLVM_BIN` if the LLVM tools
are outside `/opt/homebrew/opt/llvm/bin`. Zig cross-links the Linux and
Windows builds. The bridge owns a Slarp session per RefCounted player.
Godot submits a bar's candidate notes together. A rejected row discards the
batch before the conductor queues any of its notes.

The last command needs Node and a Wasm-capable Slarp compiler. It writes
the browser module to `build/muziek/music.wasm`, exports all five scores
and compares both players. See [web/README.md](web/README.md) to build the room.

The check first plays each score with normal variation and then with
timing jitter, velocity variation and random omissions disabled. Compare
the captures under `build/muziek-checks` when changing the adapter.
Both hosts should agree on act, phrase, bar, active parts, axes, tempo,
note events and stingers. The browser exporter handles word probabilities
and pattern cycles up to 64 turns. It rejects random groups and random
stingers. Godot evaluates those live.

## In the game

`modules/muziek/speelplan.gd` converts a Stuk into the tables used by both
hosts. A rejected table leaves the orchestra stopped. The game keeps the
live player in `dirigent.gd`. A guest supplies the host's bar, round,
tempo and axes to `music_follow` and then restores the active parts with
`music_follow_layer`. The host bar number seeds the random draws. Guest
clock correction changes only the playback speed. An interrupted or
failed performance drops its instance. Restarting creates a new one.

Run the commands at the top of `tests/muziek_module.gd` for score, clock,
error recovery and simulated multiplayer checks, and
`tests/muziekkamer_module.gd` for the room controls and audio engine.
