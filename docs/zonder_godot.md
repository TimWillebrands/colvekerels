# Without Godot

For who works on taking Godot out. The game becomes one program in Slarp: a host with a window, the lantern, and the core. Until that program
passes what the game in Godot passes, both work from the same sources, and nothing of Godot is deleted. When the last row below is done, Godot goes in one
change, and this page with it.

## How it fits together

| Part | Is | Knows |
| --- | --- | --- |
| `slarp/gastheer/` | The host: window, keys, sound card, network, the frame | SDL 3 (`sdl.slarp`), and the lantern |
| `slarp/toverlantaarn/` | The only renderer | Vulkan, Metal |
| `slarp/` (the core) | The rules, as in [kern.md](kern.md) | Nothing of the others |
| `wereld/` | All data: levels, prefabs, tracks, and what the `.tscn` and `.tres` of the modules hold now | |

- The parts are libraries that load at the first call, with `Exec` of Slarp (`modules/exec.slarp`). So no part has to fit in the tables of the
  compiler together with another one.
- A door (`deur.slarp`) lists its methods once. The root of the library says for whom: `slarp/spel.slarp` for Godot, `slarp/kern.slarp` for the host.

- What the core and the host both need to know, such as the numbers of a row, is in the `rijen.slarp` of that part, and both include it.
- `slarp/toneel/` builds what is seen of a document and keeps it: things in a tree (`toneel.slarp`), models, lights, ground, houses, text, particles.
- `slarp/partij/` is the match: players, network, and every module of the game, one file each.
- `slarp/geluid/` is the sound: `luid.slarp` for the game, and a library with the mixer. SDL asks that library for sound on a thread of its own, always
  under the lock of its stream, and the game takes the same lock. Slarp has no threads, so nothing else runs beside the game.
- `slarp/teken/` draws letters, paper and the toolkit of `slarp/ui/` flat on the screen.

## What it costs

- A GPU without hardware ray tracing draws with software rays, which is being worked on in the lantern: slower, and not tried on Metal.
- On a Mac the lantern has to learn to draw in a window of its own first (`Metal.open-window!`).

## Build it and try it

Everything goes with the compiler of `SLARP` (it needs the module `Exec`) and lands in `build/dev/`, which has links to `wereld/`, `modellen/`,
`levels/`, `sfeer/`, `geluid/` and `klanken/`.

| | |
| --- | --- |
| Check | `$SLARP check slarp/gastheer/spel.slarp` |
| The game | `$SLARP com slarp/gastheer/spel.slarp -o build/dev/colvekerels` |
| The rules | `$SLARP com --library slarp/kern.slarp -o build/dev/kern.so`, after a change in a door or in the rules |
| The lantern | `$SLARP com --library slarp/toverlantaarn/bibliotheek.slarp -o build/dev/toverlantaarn.so` |
| The sound | `$SLARP com --library slarp/geluid/bibliotheek.slarp -o build/dev/geluid.so`; `libbarelymusician.so` lies beside it |
| Play by a script | in `build/dev/`: `./colvekerels --ruleset=stroe --verborgen --vast --robot=FILE`; `slarp/gastheer/robot.slarp` has the lines |
| Two computers | `--host --port=24600` and `--join=localhost:24600` |
| A test | `$SLARP test slarp/partij/knal_test.slarp`: a whole match without a screen (`slarp/partij/stil.slarp`), in two seconds |

## How a module is moved

A module of Godot (`modules/NAME/`) becomes one file, `slarp/partij/NAME.slarp`, with a defmodule of the same name with a capital. `knal.slarp` is the
smallest example, `ballen.slarp` a larger one. When a module is long, cut it in files by what they do, and not by what Godot had.

**What to keep.** The rules are in the core already, and stay there: the file calls them through the door (`slarp/NAME/deur.slarp`), with
`(Lichaam.row &row)` and `(Rij.field-count)` for a row. Move what the GDScript did around them. A number that a designer can change stays in a document.
A rule that you still find in GDScript goes to the core, with its test. What nobody uses any more does not move.

**Its line.** `slarp/partij/partij.slarp` lists the parts in the order of a tick, and `deel.slarp` tells what a part can have: `setup!`, `begin!`, `hands!`,
`tick!`, `late!`, `frame!`, `tell-all!`, `left!`, `end!`. The order is that of the modules in the levels.

**Its numbers.** `setup!` gets the shelf of documents, the level, the thing of the module in it, and the lamps. A document cannot be kept, so read
everything into rows and lists right there: `(Boek.plain-row b thing (Tuning.names))` for a defrow, `Boek.real`, `Boek.word`, `Boek.numbers`, `Boek.pairs`.
Defaults come from the kind in `wereld/soorten.slarp`. `Boek.part` finds a part by its kind and `Boek.named` by its name. What was in `.tres` and
`.tscn` files of the module is in `wereld/waarden/`.

**What it shows.** A thing that comes and goes in a match is a mold: `(Stuk.load! shelf &(str "waarden/torens") lamps)` in `setup!`, then `(Stuk.make! word
Toneel.WORLD &place)` gives a node, `(Toneel.find node (Woord.of "Mond"))` a part of it, and `(Toneel.free! node)` takes it away. `Stuk.shapes!` and
`Lichaam.stand!` make it solid; `Lichaam.remove!` ends that. `Toneel.place!`, `show!` and `tint!` change a thing (a tint is light, so
`(Stof.light x)` for a colour as on a screen, and plain paint only takes it with `vertex_color_use_as_albedo`). `Beeld.own!` gives one thing paint of its
own, `Vuur.burn!` changes a light, `Deeltjes.burst!` and `flow!` start particles, and `Opschrift.hang!` hangs text in the world. What stands in a level
is found with `(Baan.every "startplek" i body)`.

**What happens.** An event of the bus or of the network is a message in `slarp/partij/berichten.slarp`, with who hears it: `here` stays on this computer,
`host` goes from the host to everybody, `ask` from anybody to the host (`Net.sender`). One list, so you see there what an event does. Words travel as
numbers: `(Woord.of "nekker")`. What a payload held as a Dictionary becomes parts with names, or several messages. Positions many times a second are a
stream at the end of that file. There are no replicated sets: the host keeps its things, tells each change with a message, and `tell-all!` tells a
newcomer all of it with `tell-one!`.

**Who else.** A service is a module: call it by its name, `(Kolvers.eye-height &k)`. It may not be in the match, so its functions must give a calm answer
then. Is a module that you need not moved yet, then make its file with only the function that you need, that answers calmly, and say so in a comment.
Whoever moves it finds it there. Names follow the old service: `is_loose(id)` is `(Ballen.loose? id)`, and `!` stands behind what changes something.

**Hands.** Ask `(Handen.pressed? Handen.OTHER)` in `hands!`, and `Handen.use-up!` when you do something with it. A new key is a line in `handen.slarp`.

**Time and chance.** `Klok.STEP` is a tick, `Klok.ticks` counts them, `Klok.frame` is the time of a picture. Nothing in a rule looks at another clock.
Chance in the game comes from one die of the host.

**Across matches.** What must stay when everybody travels to the next level (`ctx.session`) stays in the module; `end!` forgets all the rest. After it no
thing of the module may be left on the stage.

**Prove it.** Write `NAME_test.slarp` beside it with the cases of the old test in `tests/` that still say something. Compare the picture with the game in
Godot where it shows something. Then change its row below.

## Where it stands

| | State |
| --- | --- |
| Window, keys, mouse, controller events | There (`slarp/gastheer/`); tried on Linux only, and no controller yet |
| The lantern in that window | There for Vulkan |
| The core behind plain C functions | There (`slarp/kern.slarp`) |
| Flat drawing: letters, the toolkit of `slarp/ui/`, the paper theme | There (`slarp/teken/`) |
| Models and pictures: `.glb`, `.png`, the paint of `sfeer/model_import.gd` | There |
| Building a level from `wereld/` (`bouwdoos/`, `sfeer/`) | There, but for what moves: gates, ships, bells |
| What was in `.tres` and `.tscn` of the modules | In `wereld/waarden/` |
| Network: sessions, messages, streams | There over UDP; lockstep and Steam are not |
| Players, balls, blast, bonuses | There |
| The other modules of a match, one by one | |
| Sound: the mixer and the engine of the music | There (`slarp/geluid/`); tried on Linux only |
| Effects, music, Babbel | |
| Menu, screens, editor | |
| Tests and scripts that start Godot | |
| Installers | |
