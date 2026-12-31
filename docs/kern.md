# The core

For who writes or moves a rule of the game. The core is the game without a
picture: rules and numbers, written in Slarp in `slarp/`. Godot is the editor
in which levels and numbers are made, and for now it also does the input,
picture, sound and network. The aim is that everything that makes
Colvekerels what it is ends up in the core, so that one day another host than
Godot can run it: another renderer, a browser, SlarpOS. The first of those is
there: [the lantern](maken.md#the-lantern) draws the world without Godot.

[The Slarp core](maken.md#the-slarp-core) tells how to build it and where the
files are.

## What goes where

Ask of a piece of code: **would this still be true with another renderer, or
with none?** Then it belongs in the core.

| | Holds | For example |
| --- | --- | --- |
| **Editor** (scenes, exports, resources) | Every number and place that someone may want to change | How tough a kaasdief is, the waves of a chapter, where a hill lies |
| **Core** (`slarp/`) | What follows from those numbers | When a wave comes, what a hit does, how high the ground is |
| **Shell** (GDScript) | Everything that touches Godot | Nodes, keys, meshes, sounds, packets, the bus between modules |

A shell script reads the editor's numbers, tells them to the core, and does what
the core answers. When a shell starts to decide something about the game, that
decision belongs in the core.

## Principles

1. **Numbers in, numbers out.** The core knows no node, scene or resource. Only
   the bridge in `slarp/godot/` and the door of each part, `deur.slarp`, know that
   Godot exists.
2. **The core never calls out.** Does it need something of the world, then its
   call ends with an event, and the shell answers with the next call. The waves
   say SPAWN; the shell makes the spirit and says `born`. Must the shell look
   again halfway, then the call stops there: the towers say LOOK after a hit, and
   the shell calls `go_on` with the spirits as they are then.
3. **The same calls give the same answers.** No clock, no random numbers, no
   globals. Time comes in as `dt`, chance as a number that the shell draws from
   `ctx.chance`. Nothing that only looks or sounds draws from it.
4. **Every fact has one owner.** Is it in the core, then the shell asks for it
   and keeps no copy. Does the editor own it, then the shell tells it again when
   it may have changed.
5. **Check once, at the door.** A call from outside refuses a row that does not
   fit: it changes nothing and gives `false`. Inside nobody checks again.
6. **The core names its rows.** `(defrow Rules cell sand ...)` is the only list
   of those names. The shell asks for it and looks up exports with the same
   names, so nobody counts places in a row.
7. **Parts do not know each other.** Waves and spirits meet in whoever stands
   above them: the modules in the game, a test in Slarp, later a match in Slarp.
   What two parts have in common is a part below them, as `Regie` is below both
   directors. It is written once, also on the side of the shell.
8. **The host decides.** Clients get its packets or its state and work out only
   what they show between two of them.
9. **There is no second version.** The library is part of the game on every
   system. A rule that moves to Slarp goes from GDScript in the same change.

## What a part looks like

A part has one state that the shell owns: `Wereld` (the spirits), `Golven` (a
defence), `Bestorming` (an attack), `Land` (the ground), `Aanvoer` (the supply),
`Town` (the towers), `Natuur.World` (what is solid and what rolls), `Sessie` (the
music), `Spreker.Speaker` (who babbles). It has four kinds of functions:

| | | A director | Ground |
| --- | --- | --- | --- |
| **Tell** | the numbers of the editor | `set-rules!`, `add-wave!`, `set-players!` | `lay-out!`, `lay!`, `add-road!` |
| **Do** | time or a deed goes by; gives events | `step!`, `next!`, `leaked!` | `settle!` |
| **Ask** | changes nothing | `phase-now`, `preview` | `height-at`, `vertices` |
| **Follow** | on a client | `receive!`, `wait!` | |

Numbers are told once a tick, so what changes in the inspector counts from the next
one. A deed takes only what is new about it: `leaked!` a spirit and its lives, not
how many play. When a deed changed something that every peer has to know, its last
event is STATE, once; the shell then sends what `state-of` gives.

A deed that needs several answers is a tick with questions. `SlarpSupply` begins
with `tick`; `next` gives events until one is a question, the shell answers with
a call, and the next `next` goes on in the same tick. No answer means no.

Building (`slarp/bouwsels/`) must look at the world while it reasons. The shell
makes a wish and answers questions until DONE; the core starts over with every
answer, so a rule reads as if it could look. A new question goes in `vraag.slarp`
and in `_answer()` of `bouwsels.gd`.

The strokes (`slarp/slag/`) are played in two steps, because a ball that lies in
reach is played: `launch` says where to feel, `leave` gives every ball that goes.

Growth, the purse and the race go one way round, on every peer. What the host calls
gives events or records and changes nothing that others see. The shell sends them,
and every peer, the host too, tells its core what came in: `receive!`, `lay!`,
`passed!`.

The tricks of the spirits (`slarp/streken/`, state `Haunt`) work the same way: a
tick asks which spirits, balls or towers there are and what a ray meets. Each trick
is one file with the same six names, and the list `tricks` makes the dispatch.

The core knows no text. The id of a node, or a route, is a number that the shell
gives it (`core/woorden.gd`); 0 is no text.

Keep the door narrow. One `settle!` that does the roads, the wear and the water in
the right order is better than five calls whose order the shell must know. Do not
call the core for every point of a field or every spirit: give and take rows.

On the other side `core/kern.gd` makes a part and fills its rows:

```gdscript
var _core := Kern.make(&"SlarpMobs")

func _tell_rules() -> void:
	_core.set_rules(Kern.row(self, _core.rule_names()))
```

The music is the one part that takes its rows in a fixed order. The same tables go
to the player in the browser (`tools/muziek/`), which knows no names.

### Two parts that share most of what they are

The directors show how. `Regie.Match` is a type with a hole, `(Match own)`: lives,
phase, clock and what is still to come, and in `own` what only this director has.
The functions of `Regie` work for any `own`, so the bridge binds the same ones to
both classes: `director` in `slarp/regie/deur.slarp` lists them once.

| | Both | Defence | Attack |
| --- | --- | --- | --- |
| Core, `slarp/regie/` | `regie.slarp` | `golven.slarp` | `bestorming.slarp` |
| Shell | `modules/golven/regie.gd` | `golven.gd` extends it | `modules/bestorming/bestorming.gd` extends it |
| Numbers | `Regie.Rules` | `Golven.Pace` | `Bestorming.Pace`, `Bestorming.Place` |

A third kind of match, a race or a siege with waves, is a third `own`.

## What a new feature may touch

A feature lives in its own folders: `slarp/<part>/` with its rules and its door,
`modules/<name>/` with its shell and numbers, `tests/`. Outside them it may add one
line to each list that exists to be added to:

- `slarp/spel.slarp`: the include of a new part, and the names of its classes;
- a ruleset in `rulesets/`: the module;
- `tests/alles.slarp`: the test;
- the table [below](#what-is-in-it).

Does it need more than that, then a seam is missing. Make the seam first, in a
change of its own, and then the feature. `tools/keur_naden.slarp` checks what a program
can check of this: that no module loads a file of another, that nothing below the
modules loads one, that no two parts of the core need each other. It is the test
`naden`. The few exceptions stand in it, each with its reason. The seams there are:

| A feature wants to | It uses | It does not |
| --- | --- | --- |
| ask or tell another module something | a service of `ctx`, or the bus | preload its script |
| know what stands in the level | `ctx.markers` with the name of a group | look up "arena" |
| tell a late player how things are | `ctx.net.on_joined`; it ends with the match | connect a signal |
| give or read a bonus | `ctx.grant`, `ctx.bonus` and `ctx.bonuses`, with a key of its own such as `loop.sprong` | add a field to `waarden`, or look up "mods" itself |
| know where players stand | `ctx.feet`, or `ctx.everybody` for rows to give the core | look up "kolvers" and read positions one by one |
| let something cost, pay or stay locked | `ctx.coins`, `ctx.pay`, `ctx.earn` and `ctx.unlocked` | look up "treasury" or "progress" itself |
| show what is being placed | `sfeer/schim.gd` for the see-through look, `Opschrift.floating` for its label | make its own ghost material |
| let something rest between two uses | `core/beurten.gd`: so many at once, one back every so many seconds, with a bonus for each | count seconds itself |
| do something with what is solid or rolls | `Brug.also` in its own door: more methods on `SlarpPhysics`, over the same world | add a method to the door of `natuur` |
| share a rule with another part | a part below both, as `Regie` | include its neighbour |
| be a trick, a class, a piece or a tower | a file or resource next to the others of its kind | a branch on its name somewhere else |

The libraries in `addons/slarp/bin/` are one piece, so two branches that both
change the core always conflict there. Take either side, merge the sources, and run
`tools/bouw_slarp.slarp`; `tests/alles.slarp` does it by itself, because the stamp
`gebouwd_van` no longer fits.

## Moving a system into the core

1. Look for the rule, not for the file. What of it would be true without Godot?
   Does a rule hang on what is solid, then split the question from the judgement.
   For the place of a tower the core says where to feel (`feelers`), the shell
   casts those rays in `ctx.physics`, and the core judges the row (`ground`).
2. Write down what the old code answers before you change it: heights, events, a
   scripted fight. Compare that with what the new code answers.
3. Write the part with its `*_test.slarp`, then the methods in its `deur.slarp`,
   then make the module a shell. Exports, service, bus and network events stay as
   they are, so nobody else notices.
4. Take the old code out. Its tests in `tests/` stay when they check the seam;
   the cases of a rule go to the `*_test.slarp`.

## Testing at the right height

Test a thing at the lowest place where it can go wrong. Lower is faster:

| Where | Takes about | Tests |
| --- | --- | --- |
| `slarp check FILE` | 0.05 s | Does it compile |
| `tools/bouw_slarp.slarp --toets` | 0.5 s | The rules, up to a whole match with spirits |
| `tests/alles.slarp NAME` | 1 s | One module in Godot: does the shell tell and do the right things |
| `tests/alles.slarp` | under a minute | The game: physics, network, levels, music |

The tests in `slarp/regie/` play a whole defence and a whole attack, with spirits,
without Godot. When a rule spans two parts, test it like that. A row of numbers that
more than one test needs stands in one file next to the part, such as
`slarp/geesten/oefenveld.slarp`: a new number then goes in there and nowhere else.

## Speed

Measure before you make a rule faster. In a match without a picture, the core's own
code takes about 6% of the time and Jolt another 5%; the rest is Godot. `slarp asm
slarp/spel.slarp`, linked with clang as a library, has the names of the functions,
so that `sample` on a Mac shows where the time goes.

- Do not copy a whole struct to look at its number: `find` and `id-at` of a list
  (`slarp/basis.slarp`) read nothing else.
- Vectors (SIMD) help in a long loop over a row of numbers. Ours are Float64, so
  two at a time: `trace!` in `slarp/land/land.slarp` takes a quarter less time with
  them. In a list of some tens of things they were slower than a plain loop.
- A faster rule gives the same answers, to the last digit. Compare the ground of a
  level, or a match that plays itself (`tests/speel_module.gd`), before and after.

## The room of the compiler

Slarp compiles the core as one piece, and its tables are full at 1,500,000 nodes. The
error then says which macro made the most. A macro is copied out at every use,
so a long body in `list-of`, `defrow` or `Brug.class` counts for every list, row
and class. Keep the work in a function and let the macro only call it. What a macro
works out on the way counts too, and each call copies all of its arguments: let a
`defndynamic` go through a list, not a macro that calls itself. (That and shorter
comparisons in `Brug.class` took the core from 507,000 to 486,000 nodes.)

The bindings of Jolt that come with Slarp took 60,000 of them, for functions that
nobody here calls. `tools/snoei_jolt.slarp` writes `build/jolt.slarp` with only what
`slarp/` uses, each time that `tools/slarp` runs. A new `Jolt.Something`
needs nothing but the next build.

## The physics

`slarp/natuur/` is the physics of a match, with Jolt Physics below it. Jolt is a
library of its own (`addons/slarp/bin/*/libjoltc.*`); nothing else in `slarp/`
knows it. A `World` has a hole for the rules of what moves in it, as `Match` has:
`slarp/ballen/` fills it with the balls. `loper.slarp` pushes a body on legs
through what is solid, and `slarp/kolver/` says where to.

`core/natuur.gd` is the shell. It tells the core which StaticBody3Ds are in the
tree, so a level is made in the editor as always. Godot's own physics is off in
the game (`3d/physics_engine` is `Dummy`), and on in the editor. So a ray, an
Area3D or a RigidBody3D of Godot does nothing in the game: ask `ctx.physics`.

## What is in it

One line per part. A class has its door in `slarp/<part>/deur.slarp`; the shell is
the script that makes it.

| `slarp/` | Holds | Class | Shell |
| --- | --- | --- | --- |
| `aanvoer/` | The supply: veins, mills, feeding | `SlarpSupply` | `modules/aanvoer/` |
| `aanwas/` | Growth: experience, choices, the guild | `SlarpGrowth` | `modules/aanwas/` |
| `agenda/` | The lesson of a first match, point by point | `SlarpLesson` | `modules/agenda/` |
| `babbel/` | How a text is said: syllables with a melody | `SlarpBabble` | `modules/muziek/babbel.gd` |
| `ballen/` | The balls that roll in the physics | `SlarpBalls` | `core/natuur.gd`, `modules/ballen/` |
| `beurten/` | How often somebody may do a thing that has to rest: the blast, the pole | `SlarpTurns` | `core/beurten.gd` |
| `bouwsels/` | The pieces to build with: join, stretch, may it stand | `SlarpPieces`, `SlarpMeasure` | `modules/bouwsels/` |
| `geesten/` | The spirits: walk, get hit, burn | `SlarpMobs` | `modules/geesten/` |
| `kolver/` | How a kolver moves, and what carries it | `SlarpWalk`, `SlarpRides` | `modules/kolvers/` |
| `kunsten/` | The leap with the pole, the stroke at a friend | `SlarpArts` | `modules/kunsten/` |
| `land/` | The ground: heights, roads, water | `SlarpLand`, `SlarpForm` | `bouwdoos/veld.gd`, `bouwdoos/landvorm.gd` |
| `muziek/` | The conductor | `SlarpMusic` | `modules/muziek/` |
| `natuur/` | The physics, over Jolt | `SlarpPhysics` | `core/natuur.gd` |
| `parcours/` | The race | `SlarpRace` | `modules/parcours/` |
| `pers/` | Unpacks the instruments | `SlarpPress` | `modules/muziek/orkest.gd` |
| `regie/` | The match directors | `SlarpWaves`, `SlarpSiege` | `modules/golven/`, `modules/bestorming/` |
| `schatkist/` | The purse and the coins | `SlarpPurse` | `modules/schatkist/` |
| `slag/` | The strokes | `SlarpStroke` | `modules/slag/` |
| `stoot/` | Friendly fire: what a ball, a shot or a burst does to a kolver | `SlarpBumps` | `modules/stoot/` |
| `streken/` | The tricks of the spirits | `SlarpTricks` | `modules/streken/` |
| `torens/` | The towers | `SlarpTowers` | `modules/torens/` |
| `uittreding/` | The mind that leaves at the top of a lob: when, how long, how many bolts | `SlarpMinds` | `modules/uittreding/` |
| `veldtocht/` | The campaign: what is open, the run, the journeys | `SlarpCampaign` | `modules/veldtocht/` |
| `vlieger/` | The plane: how it flies, its hail, what a crash is worth | `SlarpPlanes` | `modules/vlieger/` |

`SlarpBalls`, `SlarpWalk`, `SlarpRides` and `SlarpArts` are not classes of their own
for Godot: `Brug.also` puts their methods on `SlarpPhysics`, because they work in the
same world. So the shell calls them all on `ctx.physics.core`.

`godot/` is the bridge, and `basis.slarp` has the vectors, lists and rows that all
parts use.

Beside the core stand the libraries of the editor, with the same rules: `werkplaats/`
(the document, its panels, the handles in the world and the music sheet) and `notatie/`
(the notation of music). They are all about text, which the core does not know. See
[The workshop](werkplaats.md); `tools/bouw_werkplaats.slarp` builds them. What their
screens are made of is `slarp/ui/`, see [The toolkit](ui.md).

Still in GDScript, among others: the six classes, the hats and the bonuses by name
(`waarden`), which only remember who has what, the skittles, and the test range
(`proef`), which measures and is no part of the game.
The hand that aims and turns stays in the shell; so do the camera, the screens and
the sounds.
