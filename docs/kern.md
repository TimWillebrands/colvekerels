# The core

For who writes or changes a rule of the game. The core is the game without a
picture: rules and numbers, written in Slarp, in the folders of `slarp/` that
have a door. Around it stand the match, the stage, the screens and the host. The
core makes Colvekerels what it is, and another renderer or another system leaves
it as it is.

What the rules are is in [The rules of the game](regels.md), and which folder of
`slarp/` lies above which is in [Layout](maken.md#layout). This page is about how the rules
are built. [The Slarp core](maken.md#the-slarp-core) tells how to build it
and where the files are.

## What goes where

Ask of a piece of code: **would this still be true with another renderer, or
with none?** Then it belongs in the core.

| | Holds | For example |
| --- | --- | --- |
| **Document** (`wereld/`) | Every number and place that someone may want to change | How tough a kaasdief is, the waves of a chapter, where a hill lies |
| **Core** (a folder with a door) | What follows from those numbers | When a wave comes, what a hit does, how high the ground is |
| **Shell** (`slarp/partij/`) | Everything around it in a match | Models, keys, sounds, messages between computers |

A shell reads the numbers of the document, tells them to the core, and does what
the core answers. When a shell starts to decide something about the game, that
decision belongs in the core.

The kinds of thing that a document can hold, with their keys, defaults and help,
are in `wereld/soorten.slarp`. The editor shows what is there, so a number that is
a key can be changed by anybody.

## How it fits together

| File | Is |
| --- | --- |
| `slarp/<part>/` | The rules of one part, with a `*_test.slarp` |
| `slarp/<part>/rijen.slarp` | The rows and the events of the part: both sides include it |
| `slarp/<part>/deur.slarp` | Its door: every function that the outside may call, listed once |
| `slarp/delen.slarp` | All parts, without their doors |
| `slarp/deuren.slarp` | All doors |
| `slarp/kern.slarp` | The root of the library: both of these |
| `slarp/partij/<part>.slarp` | The shell of the part in a match |

A door is one list, `Brug.class`, with a name for each function and the types that
go in and out. Who includes it says first how to read it, with `brug-host`
(`slarp/brug.slarp`):

- **`'native`**, in `slarp/kern.slarp`: each line becomes a plain function of the
  library, such as `SlarpMobs.step`, with the state of the part as its first
  argument.
- **`'lazy`**, in the game (by `slarp/gastheer/lui.slarp`): the same functions, and
  the first call loads the library. So the game knows the types of a door and none
  of the rules behind it, and each compiles on its own.

After a change in a rule or a door build the library again; `tools/bouw_spel.slarp`
does it with the rest.

## Principles

1. **Numbers in, numbers out.** The core knows no document, model, key or
   message. It includes nothing of the match, the stage or the host.
2. **The core never calls out.** Does it need something of the world, then its
   call ends with an event, and the shell answers with the next call. The waves
   say SPAWN; the shell makes the spirit and says `born`. Must the shell look
   again halfway, then the call stops there: the towers say LOOK after a hit, and
   the shell calls `go_on` with the spirits as they are then.
3. **The same calls give the same answers.** No clock, no random numbers, no
   globals. Time comes in as `dt`, chance as a number that the shell draws from a
   die of its own (`Kans.Die`).
4. **Every fact has one owner.** Is it in the core, then the shell asks for it
   and keeps no copy. Does the document own it, then the shell reads it once,
   in `setup!`, and tells it.
5. **Check once, at the door.** A call from outside refuses a row that does not
   fit: it changes nothing and gives `false`. Inside nobody checks again.
6. **The core names its rows.** `(defrow Rules cell sand ...)` is the only list
   of those names. The shell asks for it and looks up the keys with the same
   names, `(Boek.plain-row b thing (Rules.names))`, so nobody counts places in a
   row.
7. **Parts do not know each other.** Waves and spirits meet in whoever stands
   above them: the match, or a test. What two parts have in common is a part below them, as `Regie` is below both
   directors. It is written once, also on the side of the shell.
8. **The host decides.** Clients get its packets or its state and work out only
   what they show between two of them.
9. **There is no second version.** The library is part of the game on every
   system, and a rule stands in it once.

## What a part looks like

A part has one state that the shell owns: `Wereld` (the spirits), `Golven` (a
defence), `Bestorming` (an attack), `Land` (the ground), `Aanvoer` (the supply),
`Town` (the towers), `Natuur.World` (what is solid and what rolls), `Sessie` (the
music), `Spreker.Speaker` (who babbles). It has four kinds of functions:

| | | A director | Ground |
| --- | --- | --- | --- |
| **Tell** | the numbers of the document | `set-rules!`, `add-wave!`, `set-players!` | `lay-out!`, `lay!`, `add-road!` |
| **Do** | time or a deed goes by; gives events | `step!`, `next!`, `leaked!` | `settle!` |
| **Ask** | changes nothing | `phase-now`, `preview` | `height-at`, `vertices` |
| **Follow** | on a client | `receive!`, `wait!` | |

What can change in a match, such as a bonus or where everybody stands, is told every
tick. A deed takes only what is new about it: `leaked!` a spirit and its lives, not
how many play. When a deed changed something that every peer has to know, its last
event is STATE, once; the shell then sends what `state-of` gives.

A deed that needs several answers is a tick with questions. `SlarpSupply` begins
with `tick`; `next` gives events until one is a question, the shell answers with
a call, and the next `next` goes on in the same tick. No answer means no.

Building (`slarp/bouwsels/`) must look at the world while it reasons. The shell
makes a wish and answers questions until DONE; the core starts over with every
answer, so a rule reads as if it could look. A new question goes in `vraag.slarp`
and in the answers of `slarp/partij/bouwsels.slarp`.

The strokes (`slarp/slag/`) begin with a ball that falls: `wants_ball` says when
the player's peer asks the host for one, `drop_from` where it starts, `dropped` which
one it is, and `wind` winds up once the shell says that it lies. They are played in
two steps, because the ball that lies in reach is played: `launch` says where to
feel, `leave` gives every ball that goes. `stand` tells the rules each tick who has
their feet on a floor. Only a new ball has to be waited for (`wait_of`, and `dropped`
and `struck` begin the rest anew): one that lies there can always be struck.

Growth, the purse and the race go one way round, on every peer. What the host calls
gives events or records and changes nothing that others see. The shell sends them,
and every peer, the host too, tells its core what came in: `receive!`, `lay!`,
`passed!`.

The tricks of the spirits (`slarp/streken/`, state `Haunt`) work the same way: a
tick asks which spirits, balls or towers there are and what a ray meets. Each trick
is one file with the same six names, and the list `tricks` makes the dispatch.

The core knows no text. The id of a node, or a route, is a number that the shell
gives it (`Nummers.of`, in `slarp/partij/nummers.slarp`); 0 is no text. Such a number
is of one computer alone, so what goes to another one is the word.

Keep the door narrow. One `settle!` that does the roads, the wear and the water in
the right order is better than five calls whose order the shell must know. Do not
call the core for every point of a field or every spirit: give and take rows.

On the other side the shell fills the rows and does the events. This is a tick of the
supply, in `slarp/partij/aanvoer.slarp`, a little shorter:

```clojure
(SlarpSupply.set_rules (core) (Lichaam.row &rules) (Rules.field-count))
(SlarpSupply.tick (core) Klok.STEP)
(while going
  (let [events (Nummers.kept (SlarpSupply.next (core)))]
    (if (= (Array.length &events) 0) (set! going false) (do-all! &events))))
```

What a function of the core gives is only good until the next call, so `Nummers.kept`
copies it.

The music is the one part that takes its rows in a fixed order. The same tables go
to the player in the browser (`tools/muziek/`), which knows no names.

### Two parts that share most of what they are

The directors show how. `Regie.Match` is a type with a hole, `(Match own)`: lives,
phase, clock and what is still to come, and in `own` what only this director has.
The functions of `Regie` work for any `own`, so both doors have the same ones: `director` in `slarp/regie/deur.slarp` lists them once.

| | Both | Defence | Attack |
| --- | --- | --- | --- |
| Core, `slarp/regie/` | `regie.slarp` | `golven.slarp` | `bestorming.slarp` |
| Shell, `slarp/partij/` | `golven.slarp` | `golven.slarp` | `bestorming.slarp` |
| Numbers | `Regie.Rules` | `Golven.Pace` | `Bestorming.Pace`, `Bestorming.Place` |

A third kind of match, a race or a siege with waves, is a third `own`.

## What a new feature may touch

A feature lives in its own files: `slarp/<part>/` with its rules, its rows and its
door, `slarp/partij/<part>.slarp` with its shell, and a test beside each. Outside
them it may add one line to each list that exists to be added to:

- `slarp/delen.slarp` and `slarp/deuren.slarp`: a new part of the core;
- `slarp/partij/partij.slarp`: the shell, at its place in the order of a tick.
  `deel.slarp` there tells what a part can have: `setup!`, `hands!`, `tick!`,
  `frame!` and more;
- `slarp/partij/berichten.slarp`: a message, what is in it, and who hears it;
- `wereld/soorten.slarp`: a kind, with its keys. A level then names it under `rules`.
  Is it nearly another kind, such as one more tower, then it is `like` that one;
- the table [below](#what-is-in-it), and a chapter in [regels.md](regels.md).

Does it need more than that, then a seam is missing. Make the seam first, in a
change of its own, and then the feature. `tools/keur_naden.slarp` checks what a program
can check of this: that a folder includes only what lies below it, that the core
includes no door and nothing of the host, the stage or the match, that no two parts of
the core need each other, that every part is in both lists, and that a library of
others is known in one place. It checks the documents too: every kind under `rules` has a
part of the match, and every key has code that reads it. The few exceptions stand in it,
each with its reason. The seams there are:

| A feature wants to | It uses | It does not |
| --- | --- | --- |
| tell others that something happened | a message in `berichten.slarp`: `here` stays on this computer, `host` goes from the host to everybody, `ask` from anybody to the host | call each part that may want to know |
| send something many times a second | a stream, at the end of that file | send a message every tick |
| answer messages by a list from a document | `Nieuws` | name them one by one |
| tell that something is not right, and go on | `Klacht.tell!` | print it itself |
| know what stands in the level | `Baan.every` with the name of a kind | keep a list of its own |
| be used with a key by who stands at it | `Gebruik.offer!`, or a kind that is `like gebruikspunt`; and hear `Used` | look who is near and read the key itself |
| tell a late player how things are | `tell-all!` | count on a message of before |
| give or read a bonus | `Waarden.grant!` and `Waarden.total`, with a key of its own such as `loop.sprong` | add a field for it to another part |
| know where players stand | `Kolvers` | keep positions itself |
| let something cost, pay or stay locked | `Schatkist.spend!`, `Schatkist.add!` and `Aanwas.unlocked?` | keep coins or nodes itself |
| let something rest between two uses | `slarp/partij/beurten.slarp`: so many at once, one back every so many seconds, with a bonus for each | count seconds itself |
| ask what is solid | `Lichaam.ray` and the others there | speak to the physics by another way |
| do something with what is solid or rolls | `Brug.also` in its own door: more functions over the world of `SlarpPhysics` | add a function to the door of `natuur` |
| share a rule with another part | a part below both, as `Regie` | include its neighbour |
| be a trick, a class, a piece or a tower | a file or a thing next to the others of its kind | a branch on its name somewhere else |

## Adding a rule

1. Look for the rule, not for the file. What of it would be true without a picture?
   Does it hang on what is solid, then split the question from the judgement. For the
   place of a tower the core says where to feel (`feelers`), the shell casts those
   rays, and the core judges the row (`ground`).
2. Write it in the part with a case in its `*_test.slarp`, and then the line in
   `deur.slarp`.
3. A number in it that somebody may want to change is a key in `wereld/soorten.slarp`,
   and a name in the `defrow` of the part.
4. Let the shell tell what is new, and do what is answered.
5. Tell it in [regels.md](regels.md), without the number.

## Testing at the right height

Test a thing at the lowest place where it can go wrong. Lower is faster:

| Where | Tests |
| --- | --- |
| `tools/slarp check FILE` | Does it compile |
| `tools/slarp test slarp/<part>/<part>_test.slarp` | The rules of one part |
| `tools/slarp test slarp/partij/<part>_test.slarp` | A whole match without a screen, in some seconds: does the shell tell and do the right things |
| `tools/bouw_spel.slarp --toets [WORDS]` | All of them, or those with one of these words in their path |
| the game with `--host` and `--join` | Two computers |

The tests in `slarp/regie/` play a whole defence and a whole attack with spirits, with
nothing but the rules. When a rule spans two parts, test it like that.
`slarp/partij/stil.slarp` plays a level: it lets seconds go by, presses keys and puts
the player somewhere. It needs the libraries in `build/dev/`. A row of numbers that more
than one test needs stands in one file next to the part, such as
`slarp/geesten/oefenveld.slarp`: a new number then goes in there and nowhere else.

## Speed

Measure before you make a rule faster. `slarp asm slarp/kern.slarp`, linked with clang
as a library, has the names of the functions, so that `perf` on Linux or `sample` on a
Mac shows where the time goes.

- Do not copy a whole struct to look at its number: `find` and `id-at` of a list
  (`slarp/basis.slarp`) read nothing else.
- Vectors (SIMD) help in a long loop over a row of numbers. Ours are Float64, so
  two at a time: `trace!` in `slarp/land/land.slarp` takes a quarter less time with
  them. In a list of some tens of things they were slower than a plain loop.
- A faster rule gives the same answers, to the last digit. Compare the ground of a
  level, or a match that plays itself (`--robot=FILE`), before and after.

## The room of the compiler

Slarp compiles the core as one piece, and the game as another. The tables of the compiler are full at 1,500,000 nodes:
"input too large, a compiler table is full". A macro is copied out at every use,
so a long body in `list-of`, `defrow` or `Brug.class` counts for every list, row
and class. Keep the work in a function and let the macro only call it. What a macro
works out on the way counts too, and each call copies all of its arguments: let a
`defndynamic` go through a list, not a macro that calls itself. (That and shorter
comparisons in `Brug.class` took the core from 507,000 to 486,000 nodes.)

The bindings of Jolt that come with Slarp took 60,000 of them, for functions that
nobody here calls. `tools/snoei_jolt.slarp` writes `build/jolt.slarp` with only what
`slarp/` uses, each time that `tools/bouw_spel.slarp` runs. A new `Jolt.Something`
needs nothing but the next build.

## The physics

`slarp/natuur/` is the physics of a match, with Jolt Physics below it. Jolt is a
library of its own (`bibliotheken/*/libjoltc.*`); nothing else in `slarp/` knows it. A `World` has a hole for the rules of what moves in it, as `Match` has:
`slarp/ballen/` fills it with the balls. `loper.slarp` pushes a body on legs
through what is solid, and `slarp/kolver/` says where to.

`slarp/partij/lichaam.slarp` is the shell. It tells the core what stands in the level and
what is built, each a body with a number, and everybody asks it what a ray meets.
`vallend.slarp` beside it has what falls and rolls: the balls and the pins.

## What is in it

One line per part. Its functions are named after the list in `slarp/<part>/deur.slarp`;
the shell is who calls them.

| `slarp/` | Holds | Door | Shell |
| --- | --- | --- | --- |
| `aanvoer/` | The supply: veins, mills, feeding | `SlarpSupply` | `partij/aanvoer.slarp` |
| `aanwas/` | Growth: experience, choices, the guild | `SlarpGrowth` | `partij/aanwas.slarp` |
| `agenda/` | The lesson of a first match, point by point | `SlarpLesson` | `partij/agenda.slarp` |
| `babbel/` | How a text is said: syllables with a melody, and their sound | `SlarpBabble`, `SlarpThroat` | `kapel/praat.slarp`, `kapel/mond.slarp` |
| `ballen/` | The balls that roll in the physics | `SlarpBalls` | `partij/ballen.slarp` |
| `beurten/` | How often somebody may do a thing that has to rest: the blast, the pole | `SlarpTurns` | `partij/beurten.slarp` |
| `bouwsels/` | The pieces to build with: join, stretch, may it stand | `SlarpPieces`, `SlarpMeasure` | `partij/bouwsels.slarp`, `partij/bouwhand.slarp`, `partij/bouwsoort.slarp` |
| `geesten/` | The spirits: walk, get hit, burn | `SlarpMobs` | `partij/geesten.slarp` |
| `kolver/` | How a kolver moves, and what carries it: a rope, a ladder, a ball, the pole | `SlarpWalk`, `SlarpRides` | `partij/kolvers.slarp`, `partij/bouwrit.slarp`, `partij/kunsten.slarp` |
| `kunsten/` | The stroke at a friend | `SlarpArts` | `partij/kunsten.slarp` |
| `land/` | The ground: heights, roads, water | `SlarpLand`, `SlarpForm` | `toneel/grond.slarp`, `partij/lichaam.slarp` |
| `muziek/` | Where the music is, and how a player strikes a note | `SlarpMusic` | `kapel/dirigent.slarp` |
| `natuur/` | The physics, over Jolt | `SlarpPhysics` | `partij/lichaam.slarp`, `partij/vallend.slarp` |
| `parcours/` | The race | `SlarpRace` | `partij/parcours.slarp` |
| `pers/` | Unpacks the instruments | `SlarpPress` | `kapel/klanken.slarp` |
| `regie/` | The match directors | `SlarpWaves`, `SlarpSiege` | `partij/golven.slarp`, `partij/bestorming.slarp` |
| `schatkist/` | The purse and the coins | `SlarpPurse` | `partij/schatkist.slarp` |
| `slag/` | The strokes | `SlarpStroke` | `partij/slag.slarp` |
| `stoot/` | Friendly fire: what a ball, a shot or a burst does to a kolver | `SlarpBumps` | `partij/stoot.slarp` |
| `streken/` | The tricks of the spirits | `SlarpTricks` | `partij/streken.slarp` |
| `torens/` | The towers | `SlarpTowers` | `partij/torens.slarp` |
| `uittreding/` | The mind that leaves at the top of a lob: when, how long, how many bolts | `SlarpMinds` | `partij/uittreding.slarp` |
| `veldtocht/` | The campaign: what is open, the run, the journeys | `SlarpCampaign` | `partij/veldtocht.slarp` |
| `vlieger/` | The plane: how it flies, its hail, what a crash is worth | `SlarpPlanes` | `partij/vlieger.slarp` |

`SlarpBalls`, `SlarpWalk`, `SlarpRides` and `SlarpArts` work in the world of
`SlarpPhysics` (`Brug.also`), so the shell gives them `(Lichaam.world)` as their state.

`basis.slarp` has the vectors, lists and rows that all parts use. `notatie/` (the
notation of music) has no door: other parts include it.

Some shells have no part of the core below them, because they only remember who has what
or measure: the bonuses (`waarden.slarp`), the classes (`ambachten.slarp`), the hats
(`hoeden.slarp`), the pins (`kegels.slarp`), the blast (`knal.slarp`, with `beurten/`
for its charges), what one can use (`gebruik.slarp`), the guides one can talk with (`gidsen.slarp`)
and the test range (`proef.slarp`).

Beside the core stands the workshop, `werkplaats/`, a library of its own with the same
rules: the document, its panels, the handles in the world and the music sheet. It is all
about text, which the core does not know. See [The workshop](werkplaats.md). What its
screens are made of is `slarp/ui/`, see [The toolkit](ui.md).
