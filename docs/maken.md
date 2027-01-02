# Making Colvekerels

For who wants to change the game or add to it. Most changes need no code: see [Where to change what](#where-to-change-what).

| Read | For |
| --- | --- |
| [kern.md](kern.md) | How a rule is written. Before you write or change one. |
| [regels.md](regels.md) | What the rules are, in words |
| [design.md](design.md) | The art direction. Before you change anything that a player sees. |
| [werkplaats.md](werkplaats.md) | The editor, and how its files are written |
| [ui.md](ui.md) | The toolkit that the panels of the editor are drawn with |
| [spelontwerp.md](spelontwerp.md) | What the game wants to be: the levels, the trees |
| [wereld.md](wereld.md) | Its story |
| [Not there yet](#not-there-yet) | What is missing |

## Run and build from source

Everything is written in [Slarp](https://github.com/TimWillebrands/slarp), and there is no engine to install. You need Linux, a Mac with an
Apple chip, or [Windows](#on-windows), with `git` and [Node.js](https://nodejs.org) 22 or later, which makes the first compiler. On Linux the game takes
SDL 3 from the system, 3.2 or newer.

```sh
tools/haal_bibliotheken.slarp steam             # once after a clone: Valve's library, which may not be in the repository
tools/bouw_spel.slarp                           # builds the game, in build/dev/
build/dev/colvekerels                           # the start menu
```

The scripts in `tools/` and `tests/` are Slarp too, and start like any program. The first one that you run fetches the compiler and builds it
(`tools/slarp` says which version). `SLARP=/path/to/slarp` takes another. Without Steam's library the game runs, and cannot play over Steam.

In `build/dev/` the folders with content are links into the project. So a change in a document, a model or a sound shows at the next start, and only
a change in `slarp/` needs a build. `tools/bouw_spel.slarp --zo-nodig` builds only when something there changed.

```sh
cd build/dev
./colvekerels --solo                            # straight into the korpshuis, the hub
./colvekerels --solo --ruleset=duinen           # chapter 1; stroe is chapter 2, wiron chapter 3
./colvekerels --solo --ruleset=proefbaan        # the practice range: every system, no waves
./colvekerels --solo --ruleset=muziekkamer      # the music room
./colvekerels --ruleset=werkplaats --bestand=veldtochten/wiron/stroe    # the editor, with that file open
./colvekerels --host                            # open a session, on UDP port 24565
./colvekerels --join=192.168.1.20               # join one (address, or address:port)
./colvekerels --solo --muziek=uit               # no music; --muziek=windeken plays that track
```

A ruleset is the name of a level in `wereld/`. A chapter that is started like this begins with the points that a player would have by then
(`advance_points` in the campaign). `--ruleset` counts for the first match only: a journey brings its own.

The head of `slarp/spel/spel.slarp` lists every option. These are for who works on the game:

| Option | What it does |
| --- | --- |
| `--beeld=laag`, `midden` or `hoog` | How fine the picture is, for this run |
| `--lichter=shadow_maps,coarse_mist`, or `alles`, or `niets` | Which parts of it go the [lighter way](#lighter-ways), for this run |
| `--steam=uit`, `--zonder-geluid` | The menu without telling Steam; no sound card |
| `--torens-unlocked`, `--bouwsels-unlocked` | Everything may be built from the start |
| `--robot=FILE --vast --zuinig` | Plays by a script, one tick a frame, the same every time, and draws only the pictures that the script asks for: as fast as the computer can. `slarp/spel/robot.slarp` has the lines of such a script. Without `--zuinig` it draws every frame |
| `--verborgen --quit-after=10` | No window on the screen, and it ends after ten seconds. It says then which pictures took longest |
| `--plaatje=PATH`, `--bal=PATH` | Writes a picture, or captures the level for [the lantern](#working-on-it) |
| `--agenten`, `--geen-agenten` | Lets [agents](werkplaats.md#agents-in-the-game) in, or not, whatever the switch in the menu says |
| `--map=PATH` | Keeps what it remembers in that folder, and not in that of the player. The levels in `PATH/wereld` count too, [over those of the project](werkplaats.md#your-own-folder) |

What the game remembers of a player (hat, settings, campaign, times, own levels, [a log of matches](#what-is-kept-of-a-match)) is in `~/.local/share/Colvekerels` on Linux. This page calls that
folder `user://`, as the code does.

**Libraries of others** lie in `bibliotheken/`; `HERKOMST.md` there tells where each comes from and at which version.
`tools/bouw_jolt.slarp` and `tools/bouw_barelymusician.slarp` build the physics and the engine of the music again, for every system. They need Zig.

### On Windows

You need [Git for Windows](https://git-scm.com) and Node.js. Start the scripts in Git Bash: Windows itself cannot start a `.slarp`. SDL comes with the
project.

```sh
tools/bouw_spel.slarp                           # builds build/dev/Colvekerels.exe
build/dev/colvekerels                           # the start menu
```

- **Put the project in a short path**, such as `C:\Users\you\colvekerels`: no path in it can be longer than 260 characters.
- **The folders in `build/dev/` are junctions**, as not everybody may make a symlink. They work as the links elsewhere do. The libraries and the picture are
  copies, so a new one shows after a build.
- **Tests**: `tools/bouw_spel.slarp --toets` runs those of `slarp/`. Those that need [agents](werkplaats.md#agents-in-the-game) fail, in
  `werkbank/agent_test.slarp` and `werkbank/samen_test.slarp`, as agents do not work on Windows yet. `tests/alles.slarp` does not run: it needs `fork`.

## The editor

The game has its own editor: `Editor` in the menu. Levels, prefabs, tracks and rules are the text files in `wereld/`; you, your friends and agents
change them at the same time. **Play** goes into the level that is open, and F8 comes back. [werkplaats.md](werkplaats.md) says how it works and how
the files are written. An agent comes in with:

```sh
claude mcp add werkplaats -- tools/werkplaats_mcp.slarp            # in wereld/ of this project
claude mcp add eigen -- tools/werkplaats_mcp.slarp --eigen         # in your own folder: see A level of your own
claude mcp add colvekerels -- /usr/lib/colvekerels/colvekerels-mcp # the same, with the game that is installed
```

A match plays the levels of `wereld/`, and a host sends its own to who joins. Any other text editor will do too: the game reads the files at the
start of a match, and the editor sees when one changes.

## Where to change what

Almost everything is a number or a word in a document of `wereld/`. In the editor, choose a file in the tree at the left and a thing in it, and the
inspector at the right shows its keys, each with a line of help. **The help is the manual of a key**; it is in `wereld/soorten.slarp` with its
default, so this page only says where to look. A key that a document does not name has its default.

There are three places for a number:

- **`rules` of a level** holds the modules of its match, and what they do there. A number that is changed there counts for that level only.
- **`wereld/waarden/`** holds what is the same in every level: strokes, towers, spirits, classes, voices.
- **`wereld/soorten.slarp`** holds the kinds with their defaults. Change a default there when it should be so in every level.

### Balancing

All of it can be done from the editor, and tried at once:

1. Open the level, and choose the **difficulty** beside Play. Play begins the match with it, and F8 comes back.
2. Look at the plan: **Timeline** (Ctrl+J) shows what comes when, in a defence and in an attack, and the seconds of rest behind each wave. Drag a group for
   its moment or its number. The health, speed and reward of a spirit are in `waarden/geesten`.
3. Change what players have: **Numbers** in the tree holds the files of `waarden/`, such as Torens (damage, rate, reach, `cost`, `shots_per_ball`) and the
   strokes. Play from there plays the level that you had open before, with these numbers.
4. `rules` of the level holds what counts there only: `schatkist` (coins), `torens`, `aanvoer`, and how long a rest takes.
5. Compare by what was played: each match leaves a file in the folder `logboek`, and `numbers_sum` in it tells which ones had the same numbers. See
   [What is kept of a match](#what-is-kept-of-a-match). A match that was tried from the editor has `trial`.

What makes a level harder for everybody is in the difficulties of the campaign (`veldtocht`): `hardness`, `crowd` and `rest`.

### The world

| To change | Open | Keys |
| --- | --- | --- |
| A level | `veldtochten/wiron/`, `thuis/` | See [Building a level](#building-a-level) |
| The campaign: story, chapters, difficulties | `veldtochten/wiron/veldtocht` | See [A campaign](#a-campaign) |
| Countdown and words of a journey | `rules`, `veldtocht` | `start_seconds`, `leave_seconds`, `return_seconds`, `gate_rest_seconds`, the lines |
| The sky, the sun or moon, mist, wind, colour grade, lens | the hour in `place` of a level, such as `veennacht` | All of the kind. For every level of that hour: the defaults in `soorten.slarp` |
| The mist on the bog | the boggy `veld` of the level | The keys that begin with `mist` |
| The colours of the ground, of cobbles, of water | `veld`, `plein`, `straat`, `keienweg`, `water`, `zee` | The tones, `relief`, `puddles`, `moss_amount`, `wave_height` |
| The open sea of a level: waves, foam, how dark | `open_zee` in the level | See [The sea](#the-sea) |
| What lights a house or a lantern gives | `modellichten` | A `map` with the name of the model, and a `vuurlicht` for each light |
| What a model does in the wind and the light | `waarden/modellen` | A `modelaard` with the name of the model: `sway`, `thin` for leaves, `room` behind its panes |
| What the team must keep | the `have` in the level | `lives`, `one` and `many` (the words), `icon`, `taken` |
| The korpshuis: signs, race, bell, map table | `thuis/korpshuis` | `lesbord`, `kiempunt`, `korpsklok`, `kaarttafel` |
| Who stands there to tell something, and what | the `gids` in the level | See [A guide to talk with](#a-guide-to-talk-with) |
| The race | `rules`, `parcours` | `strict`, `give_up_seconds`, the ghost and the display |
| The practice range | `thuis/proefbaan` | `oefenpop` is a spirit that stands still, `geestenbron` sends walkers, `bouwwerk` is a piece that stands from the start |
| What burns behind the start menu | `thuis/decor` | `figurant` (a kolver at the fire), `kamp`, `vloot`, `wolken`, `uitkijk` |

### The kolver

| To change | Open | Keys |
| --- | --- | --- |
| How a kolver moves | `waarden/loop` | The first `loop` is the one that counts. See [Movement](#movement) |
| How the bog holds one | `rules`, `kolvers` | `bog_speed`, `bog_jump`, `bog_landing_keep` |
| Mouse and sticks | `rules`, `kolvers`; the wheel in `bouwmenu` | `mouse_sensitivity`, `pad_turn_speed`, `pad_curve`, `pad_dead_zone`, `pad_invert_y`; `stick_from`. Players set their own sensitivity, which multiplies these speeds, and invert the Y axis on the page *Besturing* |
| The camera behind the kolver, and how a kolver thins out when a wall pushes the camera into it | `waarden/kolver` | `kijker`: `shoulder`, `camera_radius`, `return_rate`; `gone_at`, `whole_at`, `hole` |
| A stroke: cooldown, loft, speed, damage, growth, aiming | `waarden/slagen` | A `slagsoort` each: `drijf`, `boog`, `rol`, `ratel` |
| A ball: mass, damping, bounce, looks; how it glows | `waarden/ballen` | `voorwerp`, `stuit`, `gloed` |
| The blast | `rules`, `knal` | `max_charges`, `recharge_seconds`, `radius`, `speed` |
| Pole vault, riding a ball, helping a friend up | `rules`, `kunsten` | The keys that begin with `vault`, `pole`, `ride` and `friend`. The model of the pole is as long as `pole_length`; its parts `Deel1`, `Deel2` and so on, from the foot up, slide into one another |
| Uittreding: leaving the body | `rules`, `uittreding` | `least_height`, `hover_seconds`, `bolts`. A bolt is the stroke `schicht` |
| The Vlieger: flight, fuel, hail, crash, view | `rules`, `vlieger` | `cruise_speed`, `fuel_seconds`, `pellets`, `crash_damage`. A pellet is the stroke `hagel` |
| Friendly fire: how hard a ball, an impact or a tower pushes a kolver | `rules`, `stoot` | `bounce`, `lift`, `most_speed`, `burst_speed`. What a tower does to a kolver: `shot_mass` and `shove` in `torens`. Take `stoot` out of the rules and nobody is pushed in that level |
| A class: bonuses, text, stroke, colour | `waarden/ambachten` | `mods`, `look` (a doll of `waarden/figuren`), `stroke`, `color` |
| A doll, its trimmings and movements | `waarden/figuren` | See [A figure that moves](#a-figure-that-moves) |
| The hats | `waarden/hoeden` | See [The doll and its hat](#the-doll-and-its-hat) |
| The web in which a player grows | `waarden/groeiweb` | `mods`, `shows`, `outfit`, `links`, `cluster`, `position`, `start_for`, `claw`. `tools/maak_web.slarp` lays out a new web from its tables: an even share of the circle for each `arm`, however many there are. It leaves a web alone that somebody changed after that, unless it is told `--vervang` |
| The tree of the guild | `waarden/gilden` | `requires`, `requires_any`, `keuze`, `cost`, `unlocks`, `mods` |
| Experience and points, and those to begin with | `rules`, `aanwas` | `first_level_xp`, the keys that begin with `xp`, `start_points`, `start_team_points` |

### The spirits and the towers

| To change | Open | Keys |
| --- | --- | --- |
| The waves of a defence | `rules`, `golven`; the Timeline | A `golf` has a `groep` for each kind: `kind`, `count`, `interval`, `delay`, `lane`. `difficulty` counts for all of them |
| What a wave pays, the pause, more players | the same | `wave_bonus_base`, `eb_seconds`, `count_per_extra_player`, `hp_per_extra_player` |
| An attack: which nests wake, what they send | `rules`, `bestorming`; the `nestplek` in the level | `awake_at_start`, `awake_per_nest`, `sortie_seconds`, `tougher_per_minute`, `sorties` |
| An attack: how long a sortie goes on, and the rest after it | `rules`, `bestorming` | `sorties_per_flood` (0: no rest until a nest breaks), `lull_seconds`, `sortie_bonus`, and `rest_seconds` after a broken nest |
| The lesson of the first level | `rules`, `agenda` | An `agendapunt` each: `story`, `how`, `keys`, the `event` that ticks it off, `place`, `coins` |
| A kind of spirit: health, speed, reward, gait, look | `waarden/geesten` | A `geestsoort`, and the `geest` in it for `glow`, `eye_glow` and `mist_glow` |
| A trick: leaping, stealing, veiling, staring | `waarden/streken` | `sprong`, `buit`, `sluier`, `staar`, `stamp`, `schipper`. `trick` of a geestsoort names it |
| What a ball does to a spirit | `rules`, `geesten` | `damage_per_smak`, `pass_cost`, `knock_per_smak`; for the Boogslag the keys with `impact` and `suck` |
| A tower: cost, damage, rate, reach, food, its effect | `waarden/torens` | All of it |
| Where a tower may stand, what selling gives | `rules`, `torens` | `reach`, `road_margin`, `tower_gap`, `max_slope_deg`, `sell_refund` |
| The supply: what a far ball is worth, how the mill plays | `rules`, `aanvoer`; the `ader` in the level | `far_metres`, `far_worth`, `kanjer_metres`; `stof`, `every_seconds`, `ready_max` |
| The storks: how many, how far and how fast | `waarden/torens`, the `ooievaarsnest`; `rules`, `aanvoer` | `hold`, `attack_range`, `relay_seconds`, `cost`; `bird_speed`, `shy_metres`, `hop_price`. What they look like: the map `ooievaar` there, with `flight_metres`, `wing_beats` and `wing_degrees` of the nest |
| The purse | `rules`, `schatkist` | `start_coins`, `pickup_radius`, `sweep_rate` |

### Pieces to build with

A piece is a thing in `waarden/bouwsels`, with its `aansluiting`s: the places where another piece may join.

| To change | Keys |
| --- | --- |
| Cost, name, lock, shape | `cost`, `label`, `unlocked_from_start`, and the `vorm` in it |
| How finely the wheel turns it | `turn_step` |
| How near a free end pulls it | `pull`, `pull_angle` |
| How far it stretches to close a gap | `stretch_shorter`, `stretch_longer`, `stretch_aside`, `stretch_rise`, `stretch_cut_share`; `stretch_turn`: how far its far end turns to lie flush |
| A piece that hangs and reaches down by itself | `hangs`, with `stretch_shorter` and `stretch_longer` for its shortest and longest |
| How deep the posts of a deck go down | `post_metres` |
| How a glijbaan is drawn out | `drawn`, `draw_bend`, `draw_step`, `lift_step`, `cost_by_length`, `stretch_slope` |
| What joins what | On an `aansluiting`: `kind`, `fits`, `twists`, `width`. Its +Z points out |
| A zipline, a spring board, a ladder | `tokkelbaan`: `grab_below`, `slide_gravity`, `push_off`, `release_hop`, `swing_rate`; who flies along it: `hook_side`, `hook_below`, `hook_angle`, `hook_from`; who flies into it from aside: `jerk_free`, `jerk_full`, `daze_seconds`; and for its looks `trolley`, `hook_seconds`, `rope_shake`, `hum_speed`, `trail_seconds`, `sparks_from`; `springplank`: `launch_speed`; `ladder`: `climb_speed`, `climb_accel`, `over_speed`, `release_up` |
| The grid, the reach, how high a piece must cross a road | In `rules`, `bouwsels`: `grid`, `reach`, `road_clearance` (3 lets every spirit pass), `max_pieces` |
| The build wheel: its groups and how it steers | `waarden/bouwmenu` for the groups; `rules`, `bouwmenu` for `steer_pixels`, `dead_zone`, `tap_seconds`. A tower or piece says its group with `category` |

A house or a tower may offer joins too: put an `aansluiting` in it. Those of a tower are `RandVoor` and so on at its foot and `TopVoor` and so on at its
top; keep the height of a top at half a metre and whole metres (0.5, 1.5, 2.5), so that it meets decks and stairs. An `aansluiting` of the kind `vloer` in
the middle of a piece makes it ground for towers. For a model, such as the front door of a house, it goes in the folder of that model in
`wereld/modellichten.slarp`.

### Sound, screens and the rest

| To change | Open | Keys |
| --- | --- | --- |
| An effect or a sound, and what sets it off | `waarden/effecten` | An `uitwerking`: `event`, `scene` (one of `waarden/vonken`), `sounds`, `volume_db`; `rumble` and `rumble_seconds` shake the controller of who is near |
| The sparks, smoke and flashes themselves | `waarden/vonken` | `vonk`; `flash_seconds` for its light |
| Which track a match plays, and how it follows | `rules`, `muziek` | `track`, `volume_db`, and see [The music](#the-music) |
| A track, an instrument, a voice, a mood | `stukken/`, `waarden/klanken`, `waarden/stemmen`, `waarden/gemoederen` | See [The music](#the-music) and [The orchestra talks](#the-orchestra-talks) |
| How a talk with a guide goes: its pace, its words on the screen, the frame | `waarden/gesprekken` | `camera_seconds`, `paint_seconds`, `to_each_other`, `prompt`, `leave`, `rail`, `words_size` |
| How the painting of a talk looks | `waarden/schilderijen` | A `schilderij` each: its paper, ink, pots of colour, brush, bands |
| The face of a doll in a mood | `waarden/gezichten` | A `gezicht` with the name of the mood: `eyes`, `mouths`, `brow` |
| Which picture settings there are | `waarden/beeldstanden` | `sharpness`, `most_lines`, `most_time`, `least_lines`; `shadow_maps` and the three after it for the [lighter ways](#lighter-ways). The first with `first` is the one to begin with |
| What opens where a player presses the key, how near they must be, and what the sign says | `gildetafel`, `kaarttafel`, `gebruikspunt` in the level | `does`, `reach`, `use_title`, `use_text`, `use_at`; `by_itself` to open it without the key. See [Something to use](#something-to-use) |
| How far beside a thing one may look to use it, and how large its sign is | `waarden/gebruik` | `look_degrees`, `key_size`, `title_size` |

Some things are in the code:

| To change | File |
| --- | --- |
| A default key or button | `slarp/gastheer/handen.slarp`: a line each. A binding that a player changed on the page *Besturing* overrides it, and is saved in `keuzes.txt` in their folder |
| The text and the group of an action on the page *Besturing* | `label` and `group` in `slarp/scherm/besturing.slarp` |
| The menu of a match, under Escape and Start | `slarp/scherm/pauze.slarp`; its sheets are `besturing`, `beeldblad` and `geluidblad` there. `slarp/scherm/scherm.slarp` opens it, by itself too, and `still?` in `slarp/spel/huis.slarp` says when the match stands still |
| A screen: its words, layout, sizes | `slarp/scherm/`, a file for each. `speelbeeld.slarp` lies over the game, `menu.slarp` is the start menu, `groeiboek.slarp` the book |
| The letters, the colours and the nine-part pictures of the paper | `slarp/teken/papier.slarp`; the pictures are made by `sfeer/papier/beelden/maak_beelden.slarp` |
| How the flat tiles of a model become weathered paint | The constants at the top of `slarp/toneel/verf.slarp`, and `slarp/teken/stof.slarp` for how it shines |
| A rule | The part in the core. [What is in it](kern.md#what-is-in-it) lists them |
| The version | `slarp/gastheer/versie.slarp` |
| The app of Steam that we are | `APP` in `slarp/gastheer/steam.slarp`. 480 is Valve's test app |

### Movement

Kolvers move like in Quake and Source: bunnyhopping, air strafing, surfing on steep slopes, stairs and crouch-jumping. The core does it
(`slarp/kolver/kolver.slarp`), after [SUCC](https://bearlikelion.github.io/SUCC/) 0.2.0 (MIT, its licence is beside it). Each tick
`slarp/partij/kolvers.slarp` tells it how the kolver stands and what the player wants, and gets back how it stands then. `blik.slarp` beside that file
smooths what is seen of steps and crouches, and `kijker.slarp` is the camera. What the player may expect is in
[the rules](regels.md#movement-and-rides).

The thing `loop "kolver"` in `waarden/loop` is our tuning. To try another feel (Quake, Quake 2, Half-Life, Half-Life 2, SurfsUp), drag that one to the
top of the file: the first counts.

`max_air_speed` is 0.762, as in the Quake and Source presets. It caps how fast strafing in the air adds speed, and so how fast holding strafe climbs a
surf face: 0.76 m/s up the face. The ridge of a glijbaan is level, so a kolver that only holds strafe reaches the ridge in about a second. A surfer
feathers the strafe key and looks along their speed; then the strafe turns the speed instead of cancelling it, and the height given up on the face comes
back as speed. `slarp/partij/glijbanen_test.slarp` rides them.

A deck's top is 0.5 m up and `step_height` is 0.55, so a kolver walks onto a deck from the square, and wades back onto one out of the bog. A deck on a
deck (1 m more) takes a jump, and is out of reach from the bog. Change one of these numbers and check the other.

### Building a level

A level is a file in `wereld/`: its rules, what is told of it, and the place itself. **New** in the editor makes one that can be played at once: it has
an hour, ground, a road, a gate and a wave. Or duplicate one. Draw the road first, as nearly everything looks at it.

| Piece | What it is |
| --- | --- |
| `veld` | The ground: one field of grass. It wears to earth beside every `pad` and sinks along every `sloot`. `boggy` makes it a bog. |
| `heuvel`, `dijk`, `golving` | Hills, dikes and rolling ground. They shape the `veld` under them; `meets` says how two of them join. |
| `pad` | The road that spirits take, drawn on the ground, with a `width` and a `lane`. No tower stands on it; pieces may cross high above it. |
| `have` | What the team keeps, where the roads end. How many are left are the lives. Its things stand in `map "Stukken"`. |
| `startplek` | Where a kolver appears. Used in the order of the file. |
| `ader` | A vein that gives balls of one `stof`: `ijzer`, `turf` or `barnsteen`. |
| `nestplek`, `slaper`, `agendaplek` | A nest of an attack, a sleeping spirit to practise on, and a place that the agenda points at. |
| `gildetafel`, `kaarttafel` | The table with the guild's book, and the one with the map. The reader stands on the +Z side. |
| `gebruikspunt` | A place where the key opens something: the book, the map, the hat rack. Put it at a model. See [Something to use](#something-to-use). |
| `bouwverbod`, `bouwdak` | A circle where no tower may stand, and a roof or wall top where one may. |
| `aanleg` | A row of spots where a piece may begin: the edge of a quay. Its +Z points away from the firm side. |
| `glijkam` | A slide to surf on: a ridge along a line you draw, with a steep face on one side or on both. A face of 52 to 56 degrees is good to surf on; at 50 or less a kolver does not slide. Let the first point lie a little below the deck it starts from. |
| `kiempunt` | A point of the race. With `catches` it puts back who falls that many metres below it, so let that be more than the way down of every route from there. Give it a `gate` when one can fly over it, or who does is put back to the point before. Turn it so that it faces the way on, and keep `gate_height` below any part of the course that comes by again higher up. |
| `sloot`, `water`, `zee` | A ditch drawn like a road, the sheet of water that fills it, and one with a swell. |
| `open_zee` | The open sea of flat triangles, for any level that lies on one: a prefab of `wereld/bouwstenen/`. See [The sea](#the-sea). |
| `straat`, `plein`, `keienweg` | Cobbles along a road, a square, and cobbles over hills. Paint only; `firm` makes a bog under them firm. |
| `steiger` | A jetty or bridge on posts, drawn as a line, that can carry a `pad`. |
| `schip` | Lies far out, and sails in along its line for the first wave of its `lane`, or the wave in `opens_wave`. |
| `model`, `rij`, `strooisel`, `begroeiing` | One model, a row of them along a line, one strewn over a circle, and plants that ask where they grow. |
| `muur`, `steektrap`, `wenteltrap`, `samen` | Walls with openings and stairs, for a house to climb in. One `samen` in the level joins them, so that it draws fast. |
| `stadslicht` | One light of a town, in the `Stukken` of a `have`. It goes out when it is lost, with the houses in `windows`. |
| `tochtpoort`, `kroniek` | A gate to a chapter, or to the hub when `chapter` is empty; and a board with the story of the campaign. |
| `prater`, `praatvat`, `etensbel` | One who talks, a barrel with one inside, and a bell: a ball within `reach` of the last two rings them. |
| `blok`, `huis`, `toren` | Boxes for blocking out. A finished level uses models. |

- **What is solid** for kolvers and balls: the `veld`, the masonry, and every piece whose `solid` is on. `solid` off makes it a picture.
- **The unseen walls** round a level stand in a `map "Rand"`. The Vlieger goes through what is in there, and bursts on the far field behind it. Walls
  under another name stop it in the air.
- **One hour**, such as `zeeochtend`, `veennacht` or `stormnacht`, stands in every level and brings the sky, the light and the mist.
- **A prefab** is a thing that you use more often: choose the pieces, and Make prefab in the menu of the right button.

`tests/alles.slarp level/` plays every level for a moment. A new level gets a few lines in `tools/toon_sfeer.slarp`, so that it is on the sheet.

**A new kind of piece** is a kind in `wereld/soorten.slarp` with `placed true`, and the code that builds it in `slarp/toneel/`, called from
`stukken.slarp` there; the editor then shows it by the same code. `blok.slarp` is the shortest example, `steiger.slarp` one with a line. A piece that a module asks for, and that shows nothing, only
needs the kind: the module finds it with `Baan.every`.

### A campaign

A campaign (a *veldtocht*) is a hub, a row of chapters and a story. The hub and every chapter are ordinary levels, and the module `veldtocht` takes the
whole session from one to the other. [The rules](regels.md#the-campaign) say what winning and losing do.

1. **A chapter.** Make a level with the module `veldtocht` in its `rules`, and the name of the campaign in its `campaign`. Without that module nobody
   would come back, so the chapter stays shut.
2. **Its place in the story.** Open the campaign (`veldtochten/wiron/veldtocht`), add a `hoofdstuk` to it, and fill in its `level` and what it
   `requires`: the chapters to win first. Its title and texts are in `story` of the level. While the level is not there the map says that it is not open.
3. **Its place on the map.** `map_at` is where its mark stands on the picture in `map`, from 0 to 1. `advance_points` and `advance_team_points` are
   what a player gets who starts there without the chapters before.
4. **A new campaign.** Make one with New, set its `hub`, and name it in the module `veldtocht` of its chapters. Every campaign with the same `hub` can be
   chosen at the map table there; the one that the hub itself names lies on the table at first. A campaign and its levels name each other, and the editor
   refuses a name that is not there: so make the campaign without chapters, then the level, and then add its `hoofdstuk`.
5. **A chapter without waves.** Give it the module `parcours` with `win_seconds`, some `kiempunt` and a `korpsklok`: the bell wins it.
   `veldtochten/hellingproef/` has three of them, and `slarp/partij/hellingproef_test.slarp` surfs every one from start to bell, along both routes.
6. **A campaign to practise in.** With `stays` on in the campaign nobody travels on by themselves after a win. The end tally then asks: once more, on to
   the next chapter, or back to the hub.

With `in_one_go` on, winning a chapter leads to the next one, and what everybody learned goes along. A `peil` is a difficulty: `hardness` is how tough
the spirits are, `crowd` how many come, `rest` how long the players have between two waves, all three against 1. `peil_at_start` is the one to begin with.

The host keeps the progress, in `user://veldtocht-NAME.json`; guests see that of the host they play with. `--veldtocht-bestand=PATH` uses another file, and
`--veldtocht-bestand=geen` none. `--veldtocht-terug=0` leaves everybody in the chapter after a win or a loss, with the button to play again.

### A level of your own

A level that does not have to come with the game needs no build and no place in this project. Put it in your own folder, as a campaign of one chapter or
more, and the installed game has it on its map table:

```
~/.local/share/Colvekerels/wereld/veldtochten/proeftocht/
  veldtocht.slarp      the campaign
  weitje.slarp         a level of it
```

```clojure
(campaign proeftocht  title "Proeftocht"
  prologue "Een weitje dat iemand zelf maakte."
  hub korpshuis
  map gouwen  hub_name "Korpshuis"  hub_at [0.214 0.648]
  (hoofdstuk "weitje"  map_at [0.3 0.55]  level weitje))
```

```clojure
(level weitje
  (story  title "Het weitje"  place "Achter het huis"  intro "Hier staat niets, en dat is genoeg.")
  (rules
    (kolvers)
    (ballen)
    (slag)
    (veldtocht  campaign proeftocht)
    (scherm  pick_class_at_start false))
  (place
    (ochtend "Licht")
    (blok "Grond"  at [0 -0.5 0]  size [80 1 80]  color [0.36 0.52 0.27])
    (startplek "Start"  at [0 0.5 0])))
```

- **It shows at the map table**, and under **Kies een veld** in the start menu, which goes straight into it, alone or with friends, also into a chapter that the
  story still keeps shut. A game that already runs has it too: both are read again when somebody opens them, and a level at the next journey to it. What is not of
  the game has a quill there, and the words `zelf gemaakt` or `zelf veranderd`, and stands below what comes with the game.
- **A level needs no campaign.** One that is in none, in any folder in `wereld/`, stands under **Losse velden**.
- **Copy a campaign that is there** for a real one: `veldtochten/hellingproef/` surfs, `veldtochten/wiron/` defends. Change the name of the folder, that of the
  `campaign`, and the `campaign` in the `veldtocht` of each level. Forget the last one and that level belongs to the old campaign.
- **Names** have small letters, digits, `_` and `-`. A level cannot have the name of a kind, such as `veld`. It may have the name of a level of the game: a
  campaign means the one in its own folder first.
- **A level of the game that you changed** in the editor stays beside that of the game, and [both can be played](werkplaats.md#your-own-folder).
- **Check it** without the game: `tests/level.slarp veldtochten/proeftocht/weitje --eigen` plays it for a moment and prints what is wrong. An agent has the
  tools of `tools/werkplaats_mcp.slarp --eigen`: `levels` says what can be played and why not, and `play`, `state` and `picture` try it in a game that nobody sees.
- **Look at it** with the game of this project: `build/dev/colvekerels --solo --map=$HOME/.local/share/Colvekerels --ruleset=veldtochten/proeftocht/weitje`.
- **Guests need nothing.** The host sends them the campaign, the level and [all else of their own](werkplaats.md#your-own-folder), such as a track.
- What is not a document comes from the game: models, sounds, pictures of a map, and the code of a kind. A level that needs a new one of those belongs in this
  project, and in a build.

To give it to everybody, move the folder to `wereld/veldtochten/` here.

### The sea

`(open_zee "Zee"  at [0 -14 0])` lays the triangles of De duinen over the whole level, with long waves in it. One prefab makes every sea, so a level only
says how its own is:

| Key | What it does |
| --- | --- |
| `swell`, `swell_height` | Metres from crest to crest, and how far the waves rise and fall. The sheet itself stays flat: the shader bends what one sees, so nothing collides with a wave |
| `facet`, `ripple` | The side of one triangle, and how uneven they are |
| `pace` | How fast the waves run. 0: they stand still |
| `foam`, `darkness`, `zeevonk` | White on the crests, how dark the water is, and the cold light in the crests at night |

De Hellingproef has three: bright with a good swell in `scheepshelling`, still and dark in `daken`, and a storm with zeevonk in `staande_golf`. `yaw` says
where the waves come from. The kind `water` has the same keys, for a pond of one's own.

### Making a model

Models are made in [Crocotile 3D](https://crocotile3d.com), by hand or by an agent through
[Crocbrain](https://github.com/AleisterCodely/Crocbrain-Crocotile-3D-MCP), its MCP server.

1. Save the model as `art/NAME-01.crocotile`; each later version gets the next number. One unit is one metre, and the origin is on the ground.
2. Run `tools/publish_model.slarp NAME`. It checks the newest revision and writes `modellen/NAME.glb`, with every Theatre act of the model as an animation.
3. Add its name to `model` in the kind `namen` (`wereld/soorten.slarp`). Then a level can use it: `(model model NAME at [0 0 0])`.
4. Does the wind bend it, does light come through its leaves, or has it rooms behind its windows? Then it gets a `modelaard` in `waarden/modellen`.

| Script | What it does |
| --- | --- |
| `tools/croc.slarp` | Builds a model from a short script: boards, turned parts, brushes with square texels |
| `tools/toon_model.slarp NAME` | Photographs a model by moon and fire, beside a post of 1.8 m. `LICHT=werk` before it gives a plain light |
| `tools/maak_plaatje.slarp NAME` | Makes its picture for the screens, in `modellen/plaatjes/`. `tools/maak_plaatjes.slarp` makes them all again |
| `tools/maak_geluid.slarp` | Makes the sounds in `geluid/` |
| `tools/verzin_plaatje.slarp OUT.png "PROMPT"` | A picture from a prompt, with an image model on this computer. It adds no style of its own |

A new letter, map or sound is a word in `namen` too, and `tools/keur_namen.slarp` tells when a list and the files differ.

Publishing and the MCP server need Crocbrain once per machine:

```sh
uv tool install --python 3.12 "git+https://github.com/AleisterCodely/Crocbrain-Crocotile-3D-MCP@7691c5ec17536b39e28f612479cfde4cc1973e3f"
claude mcp add crocotile -- "$(command -v crocbrain)" --workspace "$PWD/art"
```

### The look

[design.md](design.md) has the rules, the palette, the hours, and what light may cost. This is where they are in the code:

- **The hour** of a level is one thing with every number of the sky, the light, the mist and the lens. `slarp/toneel/uur.slarp` gives it to the lantern.
- **Paint in grains.** `slarp/toneel/verf.slarp` paints the flat 16-pixel atlas of a model anew at 64 texels a metre when the game reads the model. It
  makes a relief from the same tile, so a lamp rakes over a seam or a course of mortar. Nothing is kept on disk, so a change there shows at the next start.
  The ground and the cobbles are painted by the shaders on the same grid of texels.
- **Light.** A texel of the lamp colour `#ffb84a` in an atlas glows: paint a window in it and it is lit. What a lamp gives to its surroundings is a
  `vuurlicht` in `wereld/modellichten.slarp`, which comes along with every use of that model. `housed` says that it sits in the model, as in a
  lantern: then the model throws no shadow in it. A light in a level is a `vuurlicht` in the `place`.

Before you say that a visual change is done, run `tools/keur_stijl.slarp`, and look at the sheet of `tools/toon_sfeer.slarp`. `UUR=nacht` before that one shows every
level in another hour. After a change in how models look, make their pictures again with `tools/maak_plaatjes.slarp`.

### A figure that moves

Every kolver is the same model, the doll `kolver_pop`, built from rigid parts hung on empty joints (the `gewricht` prefab): `Heup` carries `DijL`,
`DijR` and `Rug`; a `Dij` carries its `Knie`; `Rug` carries `Nek` and each `Schouder`, then `Elleboog`, then `Pols`, which holds the hand and the tool.
A joint has no turn at rest, so a key on it is the turn away from the rest pose.

Each movement is a Theatre act that keys those joints: `sta-loop`, `ren-loop`, `hurk-loop`, `sluip-loop`, `lucht-loop`, `hangen-loop`, `suizen-loop`, `bungelen-loop`, `klimmen-loop`,
`stok-loop`, `laten`, `opwinden-loop`, `slag` and `bouw`. The game loops an act whose name ends in `-loop` and drops that ending, so it knows them as `sta`, `ren` and so on. The acts hold a key for every
frame, 30 a second (`hangen-loop` and `stok-loop` ten, `klimmen-loop` 32), so in Crocotile a movement is easier to replace than to nudge.

`waarden/figuren` has a `pop` for each class. The thing `Beweging` in it is a tree that says which movement plays when, and how they blend.
`slarp/toneel/figuur.slarp` moves a doll by that tree, on every peer, from what travels with a kolver: speed, crouch, on the ground or not, the look up or
down, and the wind-up; and from who holds on to a rope, a ladder or a pole, which every peer knows. On a rope `suizen` comes in with speed (`rush_from` to `rush_full` of the `pop`), and
`bungelen` is for who is dazed there. Over all that, `Kolvers.points!` holds the left arm out to a spot, so that what comes out of the kluitklauw
goes there (`Kolvers.mouth`): the pole and the blast ask it in every frame.

- **Who has no class yet** wears the clothes of the `pop` called `pop`: a coat of undyed linen, and a bare club.
- **Another class**: an `ambacht` in `waarden/ambachten`, a `pop` in `waarden/figuren` with its `coat` and its `kit`, the name of that doll as `look` of the
  class, and an `arm` in `tools/maak_web.slarp`, which gives it a start and its own part of the web. Put the class in `waarden/ambachten` where it lies on
  the wheel: the order there is that of the number keys. The tool it holds is a part of the doll's model: add it there, under the joint that carries it, and
  list it in `without`, so that no other class shows it.
- **Another trimming** that a node can give: add the part to the model `kolver_delen`, publish it, name it in `trimmings` of the dolls, and put that
  name in the `shows` of a node.
- **Another gesture**: add the act, publish, put an `eenmaal` with its name in the tree, and an entry in `gestures` of the module `kolvers`: the message
  that sets it off, the key that holds the peer, and the gesture.

### The doll and its hat

`slarp/toneel/pop.slarp` makes the doll of each player out of the one model. Crocotile made every part; the code only shows, hides, scales, shifts and tints
them, by the name of their node. It goes by five things, and
`slarp/toneel/dracht.slarp` works out the first three from the nodes of the web that the player holds:

- **What those nodes show**, their `shows` added up, those of the start among them. A name in `trimmings` is worn once its amount is 1, and is larger by what
  is over, up to `most_size`; a name in `accents` makes its limbs that much thicker or leaner. Each start and each big node has a trimming that no other
  node gives, so a doll tells which way its player went. A small node never brings a trimming, it only adds to one.
- **How many small nodes** there are. They take the doll from the first number of `own_shape` and `vivid` to the second, which it has at `grown_at`: from an
  ordinary build in faded paint to a caricature of itself in bright paint.
- **Where they lie.** Each pulls the coat to the colour of its side of the web, as hard as the `kleurwiel` in `waarden/figuren` says
  for its size. The class that it ends up nearest to gives the kluitklauw its fitting (`claw` of the start of that class), and `claw_hint` of the coat's
  colour. `slarp/teken/kleurwiel.slarp` mixes by hue, so that there is no mud between two classes.
- **The face**, a number. Everything that makes a doll its own comes from it, the same on every peer: the size of head, nose, eyes, ears, belly and limbs,
  the brows, the mouth, a moustache or none, and the colours of skin, hair and trousers.
- **The hat**, a model. It hangs on the joint of the head, as wide as the head.

The body's parts are painted almost white in the model, so the tint is the colour that you pick. Parts of the face hang under `Kop` and grow with the
head; what the coat carries hangs under `Romp`.

The host hands out the hats (`slarp/partij/hoeden.slarp`): nobody gets one that another player wears. A player keeps their hat through a journey, and
their choice and face in `user://hoed.json`.

Another hat:

1. Model `art/hoed_NAME-01.crocotile`. Its origin is the middle of the head at the hat line; the head there is 0.12 m in radius (0.13 with hair) and ends
   0.075 m higher. The front faces +Z.
2. `tools/publish_model.slarp hoed_NAME`, then `tools/maak_plaatje.slarp hoed_NAME` for its picture. Add the name to `namen`.
3. Add a `hoed` to `waarden/hoeden` with its `label`, `model` and `icon`. The order there is that of the hat rack and of handing out.

The picture of a class is a doll whose player went from its start to one of its meesters: `tools/maak_plaatjes.slarp` names the nodes (`NODES`).

### Something to use

`F` uses what a player stands at: a sign over it says the key, what it is and what one does there. To make something of that kind, put a `gebruikspunt` at a
model and choose what it `does`. The editor shows its `reach` as a ring while it is chosen. The hat rack of the korpshuis is one:

```clojure
(model "Kapstok"  model korps_kapstok  at [-5.2 0 -19.95]  solid false)
(gebruikspunt "Hoeden"  at [-5.2 0 -19.6]  does kapstok  use_title "De kapstok"  use_text "Hoed kiezen")
```

`gildetafel` and `kaarttafel` are `like gebruikspunt`, so they have the same keys. A kind of your own can be too: every thing whose kind has `does` is offered.

For something new that it does:

1. Add a word to `does` of `gebruikspunt` in `wereld/soorten.slarp`.
2. Add a function to the line `Used` in `slarp/partij/berichten.slarp`. It gets the word and the thing, and does its work when the word is its own:
   `Scherm.used!` opens the screens.
3. Does a match not always have it, then call `Gebruik.drop!` with the word in `begin!`. Nobody sees a sign that does nothing.

A part whose things have keys of their own calls `Gebruik.offer!` in its `setup!`, as `slarp/partij/gidsen.slarp` does. `slarp/partij/gebruik_test.slarp` shows
how to test it. Nothing else reads the key, so two things side by side never answer one press.

### A guide to talk with

A `gids` is a doll in the clothes of the place that a player can talk with. Everything about it is in the level, so the editor shows all of it: add one,
drag it to its place, turn its front to where people come from, and write its words in the inspector. While it is chosen, lines show the frame of the
picture, where the kolver will stand, and how near one must be.

| To change | Keys of the `gids` |
| --- | --- |
| Who it is | `title`, `look` (a doll of `waarden/figuren`), `face` (any number), `hat`, `voice` (of `waarden/stemmen`), `mood` |
| What it says by itself | `hail` to who comes near, `greets` the first time, `greets_again` after that, `farewell` |
| What one can ask | A `gesprek` under it for each thing: `question`, `answer`, `once` |
| The picture | `frame_at`, `frame_look`, `frame_fov`, `stand_at`, and `painting` (of `waarden/schilderijen`) |
| When | `reach` to talk ([Something to use](#something-to-use)), `near` to look and to hail |

In a line `{jump}` becomes the key of that action, as this player has it, and the voice says its name. A word between `*stars*` is red. `{boos}` gives the
voice and the face a mood, and `{}` ends it. Without a mood the words decide, as with everybody who talks ([The orchestra talks](#the-orchestra-talks)).
The names of the actions are the lines of `slarp/gastheer/handen.slarp`.

The sheet has room for 170 letters in a line, which is three rows; one or two read better. `slarp/partij/gidsen_test.slarp` goes by all guides of all levels and
says which line is too long, which guide a kolver cannot reach, and where a wall stands in the frame. Write as [wereld.md](wereld.md#voice) says: a line that teaches has no joke.

To see a talk, let the robot walk to it and photograph it, as `.claude/skills/verify-torengolf/scenarios/gids_praten.txt` does.

**Another guide's clothes.** The doll is that of the kolvers with other parts on it: `more_parts gids_delen`, and a `pop` in `waarden/figuren` that says in
`hangs_on` which part hangs on which limb. A part that is listed there is worn. Copy the `without` of another guide, which keeps the club and the blazer
out of sight, and choose the cloth with the paints `broek`, `kraag` and `schoenen` (`paints`, `colours`). `coat` is for the classes: `tools/keur_stijl.slarp` wants
its colour in the palette. Under a hood or a wimple set both ears to 0. New parts go in `art/gids_delen`, which needs `BUDGET=16000` to publish.
`FACE=21 tools/maak_plaatje.slarp waardin pop:waardin` makes a picture of one.

**A face** is a picture and never a shape. `slarp/toneel/gezicht.slarp` lays cells of the sheet `sfeer/gezichten/gezicht.png` on the two eyes, the two brows and the
mouth of a doll, at most `per_second` times a second, by its mood and how far the voice has its mouth open. All dolls have it, kolvers too. Draw
in the sheet with any program, or change `sfeer/gezichten/maak_gezichten.slarp`, which makes it and tells what is in which cell. `MOOD=boos MOUTH=0.8 GAZE=1` before
`tools/maak_plaatje.slarp` shows a face.

**The painting** is the last thing that happens to the picture, in `slarp/toverlantaarn/shaders/painting.slarp`. Another look is another `schilderij`, added to the names of
`schilderij` in `wereld/soorten.slarp`, that a guide names as its `painting`. The carved frame is `sfeer/papier/beelden/lijst.png`, made by `maak_lijst.slarp` beside it.
The sheet with the words is `slarp/scherm/praatblad.slarp`.

### The music

The music is not a recording. A conductor (`slarp/kapel/dirigent.slarp`) writes it a bar at a time while it plays, from a track, and
`slarp/partij/muziek.slarp` steers it with three numbers it keeps of the match:

- `progress`, 0 to 1: how far the match is. The ebb of wave n of N is (n - 1) / N, its flood adds `flood_share` of a wave. It picks the act. Each match
  track has three acts.
- `pressure`, 0 to 1: how hard it goes now. The spirits out against `spirits_full`, the share of the lives lost, a kick for every spirit that gets
  through. It rises in `rise_seconds`, falls in `fall_seconds`, and never drops under `memory_share` of how hard the last `memory_seconds` were.
- `rest`, 0 to 1: how much of a lull it is. 1 before the first wave and in an ebb once the last spirit is gone, 0 in a flood. From a half up the act
  plays its rest phrases instead of its own.

These numbers are keys of `muziek` in the `rules` of a level. [The rules](regels.md#the-music) tell what else moves them: a fight nearby, a nest, the race.

Each act turns the pressure into two axes with its own numbers: *kracht* (how full: `force_low` to `force_high`) and *waan* (how mad: `madness_low` to
`madness_high`, and `madness_build` more over the end of the act, from `build_from`). The tempo is `tempo`, plus `tempo_rise` at full pressure, plus
`tempo_build` over that same end. So an easy match hears the mild version of every act, a match that goes wrong in the middle is loud in the middle, and
the end of the second act builds into the third whatever happens.

The time between the waves is music of its own. When a wave is beaten the phrase is cut at the next bar line, the act's cadence closes it (two bars,
by the parts that name it), and its rest phrases come round: other material, played by the parts whose `tide` is the ebb, so drums and bass are gone and
the room opens. Which rest phrase is again a matter of pressure, which remembers: after a clean wave the calm one, after a wave that leaked the uneasy
one. The act stays what it is all through the lull. Before the first wave the same phrases play, for as long as the players build.

The music knows when the flood comes: the clock of the ebb. At the first bar line of the lull the conductor counts the bars that fit in what is left,
bends the tempo by at most `flood_bend` (a twentieth) so they fit exactly, and plays the act's pickup as the last of them. So the first bar of the act's
own phrases falls on the flood. That clock is the game's and the bars run on the sound card's; how far the two differ is measured over the bars of every
lull and counted in. When that flood brings the next act, its bridge is the run-up instead and the new act begins with its wave. A flood that is called
early has no run-up: the music goes over at the next bar line. An act without rest phrases plays on through the ebb. After the ending of a match the music
plays on in rest phrases until the next match (`after_match`): those of the first act after a win, of the act it was in after a loss.

A track is a file in `wereld/stukken/`. The editor opens it as a sheet ([The music sheet](werkplaats.md#the-music-sheet)); its kinds and their help are in
`wereld/stukken/soorten_stukken.slarp`:

| In a `track` | Is |
| --- | --- |
| `instruments` | The names of the instruments that it plays on, from `waarden/klanken`. |
| `act` | Key, scale, tempo, beats in a bar, the numbers above, its phrases, and the `order` they come in. For the lull `rest_order`. |
| `phrase` | `bars`, `chords` (a text for each bar: `"i"` `"iv"` `"V7"`, Roman numerals in the act's key; `"IV V7"` is half a bar each), its lines, and the pressures between which it may be chosen. Its `role` says when it comes: `flood` (the act's own), `rest`, `cadence`, `pickup`, `bridge` (on the way in from an earlier act), `won` or `lost` (the endings, which stand in the track itself). |
| `line` | A named melody in a phrase, a text for each bar in `notes`. Parts play it. |
| `use` | In an act: a phrase that stands in the track, for more acts together. |
| `part` | One voice: an `instrument`, a `kind`, a `line` or its own `patterns`, the `acts` and `phrases` it plays in, and a window on an axis (`from`, `to`, `fade`): the part comes in when the axis is inside it. `thresholds` pick a busier pattern as the axis climbs. Its `tide` keeps it to the flood (`vloed`), to the lull (`eb`), or to neither. A cadence, a pickup and an ending are played only by the parts that name them in `phrases`. |
| `control` | A knob of an instrument or of the engine that follows an axis: a filter that opens, more distortion, more reverb. With a `tide` it works only in the flood or only in the lull; of two on one knob the later wins. |
| `sting` | A few notes set off by something in the match, on the next beat and in the chord of that moment. `<1 3 5>` in one climbs a step each time it sounds. |
| `engine` | The reverb, delay, compressor and side chain of the track. |

The form moves at the seams. At the end of a phrase the conductor takes the next of the act's `order` whose pressures fit. When the progress crosses
into another act it leaves the phrase at the next bar that divides by `leave_every`, by way of the bridge. Parts change at bar lines only (a part with
`enter_every` 4 waits for a fourth bar), with some slack, so a pressure that wavers does not make a part stutter. The random choices come from the
track's `seed`: the same match gives the same music.

All players hear the same music. The host's conductor decides every bar and sends it as one small message: the track, the phrase, the bar, the tempo, how
full and how mad, and which parts play. A guest writes the notes from that, and they come out the same. Every message stands alone, so somebody who joins
halfway plays along from the next bar. A guest is behind the host by the way of the message and `cushion` (0.08 seconds that a bar lies ready, against a
late packet), and stays there by bending its tempo by at most a fiftieth, or a twelfth for the bar or two in which it got ahead of the host.
When a message comes too late the guest plays on by itself, the next bar of the phrase with the same parts, and takes up the host's at the next bar line;
after four bars without a word from the host it falls silent. The stings are each player's own: they answer what that player sees. A host without sound
conducts all the same, on a clock alone, so its guests hear music.

**Who plays it.** Nobody strikes a note on the beat to the millisecond, and an orchestra that does sounds uncanny. So every instrument has a player, who
drifts a little off the beat, hears it and comes back, within a beat and over whole phrases at once, each by themselves. Whoever hurries also plays
louder; the first beat of a bar is a little firmer; a phrase swells and lies down; the tones of a chord do not fall quite together. The tempo gives too,
and takes its time over the last bar of a phrase. The machine does none of that: a kick, a piston or a saw bass is dead on the beat, and as the madness
rises it drills whoever plays along with it. The more machine, the straighter the orchestra.

| To change | In | Is |
| --- | --- | --- |
| A player | the `klank` | `loose` (how far off the beat, typically; 0 is a machine), `behind` (below 0 it comes in early, as a choir must to be on time), `touch` (how much the hand does to the loudness; nothing on an organ) and `cents` (how far off the pitch). |
| One part of a player | the `part` | `loose` and `wander` on top of the player's own, and `roll`, a chord from low to high. |
| A whole track | the `track` | `human` (0 every note as it is written, 2 twice as loose) and `breath`, how far the tempo gives. |
| All music, while it plays | `rules`, `muziek` | `human`, over what the tracks say. In the music room it is the slider Speelhand. |

A player strays 7 to 12 ms, a band player 3 to 5. A new instrument has 0: it is a machine until you say who plays it. The rule is
`slarp/muziek/speler.slarp`. A deviation belongs to a player and a place in the music, so all peers hear the same performance, to the fraction of a tick.
The players sound 45 ms behind the clock, or nobody could come in early at a bar line. The score in the music room shows the notes as written.

Lines and patterns are written in one notation (`slarp/notatie/`):

```
5 3 4 5 | 8 7 5 ~     bars of even steps; ~ rests, _ holds the note before it
5 [3 4] 5 8           a group shares one step
[1,3,5] ~ x*4 x@3     together; four times in its step; three steps wide
<5 [5 6]> 3 x? x(3,8) in turn per round; half the time; 3 hits spread over 8
```

A number is a step of the scale (a part of the kind `toonladder`) or a tone of the chord of that moment counted from its bass (`akkoord`); `+` and `-` move
it an octave, `#` and `b` a semitone, `!` accents, `'` cuts it short. `x` is a whole chord (`vlak`) or a hit on the part's `note` (`slag`), `X` a loud
one, `o` a soft one. The sheet in the editor refuses a bar that means nothing, and the game says on its error output what it cannot read in a track.

A drum can be out of tune. The kick, the boom, the kettle, the clap and the piston each ring at a note, the one their sample is named after. A part that
strikes one has `follow_key` and that note as its `note`: every hit then moves to the nearest note that bears the name of the act's key, so the kick of an
act in E rings at E and that of an act in D at D.

The tracks are `zomeravond` (a music box that turns into a machine), `dwaallicht` (a fiddle at the stones, the same; the dunes play it) and `windeken`,
which Stroe plays: the lute piece Windeken, ascribed to Joachim van den Hove, as it stands in tablature, then as a dance with a harpsichord, then in D
minor by a metal band, with the runs of the lute as its solo. No level plays `zomeravond` or `ijzeren_ring` yet: hear them in the music room.

Their lulls: in `zomeravond` the music box by itself over the harp, then the oboe with a clock that ticks on, then the machine idling under a box that
skips; in `dwaallicht` a drone, glass and a far bell, then the flute alone over the harp, then the bells tolling over the stones; in `windeken` a
prelude for the lute, then lute and harpsichord answering each other a bar at a time, then the band stopped, a clean lute under long notes of the lead
guitar.

What happens in the match is answered in the key of the moment: `stings` of the module `muziek` name a message and the `sting` that it sets off, and
`rest_stings` the same for a lull only. A wave that let nothing through gets a flourish (`foutloos`); a tower built or sold and amber picked up are each a
note of the chord, in a lull. In a flood, or without music, those have a sound of their own (`waarden/effecten`). What the music always answers has none:
a wave that comes or is beaten, a life lost, a level, an unlock, the end. `Muziek.answers?` tells whether the music answers a message at this moment, and
then the effects keep silent.

`springtij` starts with a single wordless voice singing *Belle qui tiens ma vie*, a secular love song from
[Arbeau’s 1589 dance manual](https://www.loc.gov/item/55003658/). The score transcribes the four voices and drum rhythm from
[Peter Chubb’s public-domain MIDI](https://www.mutopiaproject.org/cgibin/piece-info.cgi?id=1) ([local copy](../tools/muziek/belle.mid)). The upper three
voices sing an octave lower. The bass drops an octave on the last repeat’s opening B-flat to stay clear of the alto. Pairs of 2/4 bars make one 4/4 bar.
The guitar answers the choir over a dotted echo, and the drum pattern passes to the muted guitars and double kick. Between waves the outer voices sing in
long notes. Wiron plays it.

`gildehof` is the piece of the hub, and not a match: one act, no ending. Its lull is what plays there, a quiet round of a little over five minutes: music
box and lute with a strain of the other tracks, an echoing guitar in E minor that slowly gathers bass, strings and soft drums, the recorder, then glass,
bells, choir and flute over one low G, and the lute again. Its own phrases are a dance for when spirits walk the range.

**To write a track**, choose New in the editor, or duplicate one. Its file is text, so a comment beside a part can say what it is for. Add its name to
`tracks` in `waarden/muziek`, so that the music room offers it, and name it as `track` of the module `muziek` in a level.

Then listen. The music room (`Muziekkamer` in the menu, or `--ruleset=muziekkamer`) plays a track with nothing around it. By hand, the sliders Voortgang,
Druk and Rust are the three numbers (Speelhand is how human the players are, all the time); otherwise one of three made-up matches (calm, wrong in the
middle, lost; each a `schijnwedstrijd` in `waarden/muziek`) sends the messages of a real one, at up to four times the speed, with the clock of its ebbs. It
shows the act (with `eb` behind it in a lull and `opmaat` in a run-up), phrase, bar, tempo, chord, both axes and which parts of the act play; a click
silences a part. The buttons under Gebeurtenissen send single messages (a tower and amber are only heard in a lull), and the keys play one instrument
of the track, laid round the note it is at home on: a kick is tried as a kick.

`Partituur` in the head of the room turns the sheet over to the score, which writes itself while the music plays (Esc turns it back). The bar that began
stands there in thin ink and a quill writes it out as it is heard. It has the clefs, signatures, beams, dynamics and numerals of a printed score; for
who does not read those, a trail shows how long a note is, a glow what sounds and the margin who plays. Red notes are stings: the music answering the
game. As madness rises the lines waver and the ink blots. An instrument that is on no staff is written on the top one, so put a new one in
`instruments` of a `notenbalk` in `waarden/partituur`.

**The instruments** are in `waarden/klanken`. The classical ones play samples in `klanken/`, cut from the FluidR3 soundfont (MIT, see `HERKOMST.md`
there); the machine's drums are made by the same script (the ones with a pitch at an E, which `--check` measures), and its basses are the engine's
oscillator. The lute is the soundfont's nylon guitar with two strings to a course. The heavy guitars are whole power chords of its clean guitar, played
through an amplifier that the script writes out (a chord only growls when its notes distort together), twice, for left and right; the toms are each tuned
to the note they ring at and played as notes of the chord, so a fill is in tune. `tools/maak_klanken.slarp` makes the samples again (it needs
`fluidsynth` and the soundfont; `--check` measures their tuning, loops and levels).

The samples are pressed: 172 of them in 47 banks, `klanken/*.klk`, 0.69 MB instead of 17.5. `tools/maak_klanken.slarp` leaves the masters, ordinary 16-bit
`.wav` files, in `build/klanken/`, outside git, and `tools/pers.slarp` presses those. `--pers` presses them again without the soundfont; `HERKOMST.md`
tells how to get them out of git. `--zoek` looks again how finely each sample has to be pressed: until its noise lies as far under what the ear would
still catch (a model of masking after ITU-R BS.1387) as that of Ogg Vorbis at quality 2. The answer is `fijner` in `klanken/klanken.json`, in dB.

The core unpacks them (`slarp/pers/pers.slarp`), and `--check` measures them with that same code. The game does it once, before the first music sounds: all
of them, in about a third of a second. They stay between matches. For ordinary files of what is in the banks:

```sh
tools/pak_klanken_uit.slarp /tmp/klanken luit harp
```

A new instrument with samples needs a bank: add it to `tools/maak_klanken.slarp`. Without a `bank` an instrument is its oscillator alone. Whoever changes
the format changes `tools/pers.slarp`, `slarp/pers/pers.slarp` and the VERSION there, and makes the bank in `slarp/pers/pers_test.slarp` again.

**The code.** `slarp/muziek/` is the core of the conductor: it chooses phrases and parts, keeps the clock of the wave, and computes the time and the
loudness of notes. `slarp/kapel/` plays: `muziekstuk.slarp` reads a track, `dirigent.slarp` conducts it, `spanning.slarp` makes the three numbers,
`orkest.slarp` queues the notes, `maat.slarp` is the message to the guests. The browser music room compiles the same sources to WebAssembly: see
[tools/muziek](../tools/muziek/README.md).

The engine is barelymusician 0.8.5 (MIT), and only `slarp/geluid/barely.slarp` talks to it. The clock of the music is ours: the orchestra asks for each
note at the exact sample that it is written for, also while the tempo moves.

### The orchestra talks

A text can be said by an instrument. The core makes syllables of it (see [How a text becomes yapping](#how-a-text-becomes-yapping));
`slarp/kapel/babbel.slarp` plays them, in the key and on the beat of the music, and the orchestra answers at the ends of sentences while the music gives way.

**In a level**: put a `prater` anywhere. Give it `lines`, a `voice`, a `mood` (empty: the words decide) and `when` it speaks: `nadert` (a kolver comes
within `near`), `geraakt` (a ball hits it) or `geroepen` (only when the code asks). Its caption appears as it is said. A `praatvat` is a barrel with one
inside; its lines are `remarks`, and it has the same `voice` and `mood`.

**From the code**:

| Call | Does |
| --- | --- |
| `(Babbel.say! &text (Woord.of "vat") 0)` | Says it, and gives a number for the line. The last is the mood; 0 lets the words decide. |
| `(Babbel.say-from! &text voice mood talker &pos)` | The same, from a place in the world. `talker` is any number that the talker keeps. |
| `(Babbel.stop! line)`, `(Babbel.hush!)` | It is cut short; everybody is. |
| `Praat.playing?`, `Praat.heard`, `Praat.mouth` | Whether a line still sounds, how many characters of it were heard, and how open the mouth is (0 to 1). |

Two talkers sound at once (`at_once`). One more takes the voice of the farthest, or of the oldest when they are as far; the loser goes on in silence. A
talker that says something new interrupts itself. Without sound all of it runs on, silently. How far one hears it is a key
of `babbel "Babbel"` in `waarden/muziek`, and so is how loud it is: `loudness` where it is quiet, `stand_out_db` for how far talk stands above the music that
is left, and `give_way_db` and `give_way_loud_db` for how far the music steps back.

**A voice** (a `stem` in `waarden/stemmen`) is an instrument in a throat. The core makes its sound, sample by sample (`slarp/babbel/keel.slarp`): vocal
folds and the instrument go through the five resonances of a mouth, and breath and consonants are noise beside them. A line is made in small pieces, a
few in every picture, and played by the orchestra while the end of it is still made. A second of a voice costs 2 to 14 ms, by how many sing along.

`reed` is how much the folds do and how much the instrument. At 0 a bassoon says “aa”; raise it when “aa”, “ie” and “oe” sound alike, as they do on glass or
a flute. `mouth` near 0 leaves the instrument bare. `hollow` makes the head larger (below 1) or smaller. `air` is breath, `push` overdrives the throat.
`crowd` puts up to eight of them side by side, each with a head, a pitch and a moment of its own; `spread` sets them apart. `consonants` is how loud the
mouth makes them, `knock` how loud the drums of the orchestra strike along. `gain` is how loud it is in a track, and `talk_db` how much louder when it talks:
set that one so that the new voice is as loud as the others, which `slarp/kapel/babbel_test.slarp` measures.

`pitch`, `range` and `speed` set the speaker’s usual pitch, pitch range and pace. Set `melody` near 1 to sing in key like the `voorzanger`, or `beat` near
1 to rap in time like the `ratelaar`.

**A mood** (a `gemoed` in `waarden/gemoederen`) bends a voice and has the `words` that call it up. `breath` turns the voice into breath: at 1 nobody hears a
pitch. `scream` forces it through a tight throat: louder, brighter, and too rough to be polite. Its `gestures` are stings whose `id` is a place in the
text: `opent`, `stelt`, `vraagt`, `roept`, `zweeft`, `rust`, `lacht`, `zucht`. A mood without `words` only comes when a text or a talker names it:
`{fluister}`, `{prevel}`, `{grom}` and `{schreeuw}` are such ones, and so are the moods made for singers: `{duister}` (low and covered), `{voluit}`
(full-chested, no scream) and `{brul}` (a scream with a chest under it). What makes a voice shrill is `scream`: even the 0.3 of `{grom}` puts almost half
of the smith’s sound between 2 and 4.5 kHz.

**Another language.** Babbel reads letters as a Dutch reader does. Write `{what the caption shows|what the mouth reads}` where that goes wrong:
`{Stand up and admit|stend up end edmit}`.

**Gibberish.** What stands `~between tildes~` is a language that sounds like the one you wrote, and is none. A consonant becomes another of its kind, so
“sex” still bites and “rebel” still rolls; a vowel moves in the mouth; an end may fall off. The time, the melody and the mood stay, and the reader still
sees the words. `slur` on the voice says how much of it happens: at 0 every word is as you wrote it, at 1 only the sound of a language is left. The same word
always becomes the same nonsense. Voices that sing a line together should have the same `slur`, or they say different things.

#### Singing a score

In the Muziekkamer, choose **De IJzeren Ring** and **Met de hand**. Set **Rust** to 0%, **Voortgang** to 80% and **Druk** to 90%, then press **Speel**.
Click **III, smid** to mute the lead. Click again to bring it back on the next bar. The header shows the words.

To write a vocal part, give a `part` a `singer` (a voice) and the name of a `line`. In the phrase, that line has `lyrics` beside its `notes`, a text for
each bar:

```clojure
(phrase "refrein"  bars 2  chords ["i" "V7"]
  (line "roep"  notes ["1! 5" "1 _"]  lyrics ["{boos}Dag Jan!" ""]))
```

Write one note per syllable. The instrument plays the second bar and covers any bar where the words do not fit. Words that begin with `_` go on with the last
note of the bar before, so a note can be held over the bar line. A text can begin with a mood, as above. Several parts can sing at once: each has its own
mouth, so a character can speak over the music. `slarp/kapel/zang.slarp` sings them.

A track in which somebody sings sounds 0.14 seconds behind its clock (`BEHIND-SUNG` in `slarp/kapel/dirigent.slarp`). A consonant comes before its beat,
and that is the room for it.

Two numbers of an act say who is the star. `sung_db` lifts the voices, or below 0 makes them one more colour of the orchestra. `sung_room_db` says how far
the instruments with a tone step back while somebody sings; drums (a `klank` that plays its sample once) stay where they are, so a chorus keeps its blow. In
the first act of De IJzeren Ring the voices stand 5 to 10 dB under the band. In the last they stand 0 to 8 under it, and 0 to 5 in the recording of the song.

#### De IJzeren Ring

The track for the last level of a campaign (`wereld/stukken/ijzeren_ring.slarp`): the whole *Ring*, in the order of the opera, with the machine of Marilyn
Manson’s *This Is the New Shit* in it.

| | Act I, *Rheingold* | Act II, *Walküre*, *Siegfried* | Act III, *Götterdämmerung* |
| --- | --- | --- | --- |
| Key and metre | E♭ major, twelve-eight | B minor, nine-eight | D minor, four |
| In the flood | 11 scenes, 88 bars | 16 scenes, 128 bars | 17 scenes, 128 bars |
| In the lull | 4 scenes | 4 scenes | 4 scenes |
| Who has the tune | the orchestra; the voices only colour it | both | the smith says it once, the orchestra answers |
| Who sings | the nixen without words, Alberich low and dark after them, Donner | the Valkyries, Siegfried at the forge; a whisper that has the beat of “babble” and not yet the word | the smith has the words, the hall shouts back, the nixen return |
| How sharp the voices are | nobody screams: `{duister}`, `{voluit}` | five bars of `{brul}` | `{brul}`, and one `{schreeuw}` before the chorus |

After a lull the opera goes on where it was, so each scene is heard before one comes back. A scene is a phrase. Its lines are those of the drums, the
guitars and the bass, and of the bed under them: `dek` (strings), `zaal` (choir) and `bodem` (basses). `ijzer` is a riff for the guitars. Leave the bed out
of a verse: the chorus is only big when what comes before it is not. In some bars a scene holds its breath: the band falls silent, the opera stands
alone, and a roll brings everything back. Keep those away from the first bars of a scene, because a wave begins there.

The song comes in by degrees. Its hook is a music box in the first act. In the second it turns up under more and more scenes, and the bridge (`schemer`)
has it nearly alone: four beats against the opera’s three, first the music box and then the celli. `onthulling` opens the last act with the Ride over the
riff of the chorus, drops everything and has the smith whisper the first line of the song. Nobody sings a word of it before that. A bridge or an opening
with the words in it makes the change sound like another track.

The words of the song stand between tildes, so they are mostly gibberish. Only “new shit” is not: it is what the babble has been working toward, and it
comes out clean. Wagner’s own words (“Nothung!”) stay what they are. At the `slur` of 0.4 that every voice has, a speech recogniser finds about one word in
six of the smith’s lines sung alone; without it, one in two. Turn `slur` down on `smid` and `mannen` for more of the song, up for less.

The Ride of the Valkyries holds the acts together. A scene that has it writes it twice, as `zang` and as `rit`: the second line is for brass and strings
of its own (the parts `rit, …`). It opens the second act, comes back after the fire and at the end with the hook in its gaps (`rit_ijzer`), calls every wave
from the second act on (`oploop`, `oproep`) and carries the last act (`onthulling`, `refrein`, `refrein_koper`, `couplet_vol`). Together with the rest of the
orchestra it stands 3 to 4 dB under the machine in the second act.

The last act does not sing the whole song. Each line of it is heard, and then the brass gets the bars that are left: the curse and the spear in the
verse, the Valkyries in the chorus. `refrein_koper` is the chorus as the orchestra has it. The orchestra stands about 5 dB under the machine there; at 8 dB
under it, what is left is a cover of the song.

The track turns the engine’s compressor off (`comp_mix` of its `engine`), which made a verse as loud as a chorus. When you add a scene, listen to it against
the ones beside it: its peaks should stay just under the ceiling of the limiter (`ceiling_db`).

The notes of the opera come from the piano score in the [Wagner Ring Dataset](https://zenodo.org/records/7672157) by Weiß, Arifi-Müller, Krause, Zalkow,
Klauk, Kleinertz and Müller (CC BY 3.0), moved to the key of the act and thinned out.

#### How a voice was measured

The mouth was set against the voice in a recording of the song: stripped from the band, one line at a time, with the same notes and words sung by Babbel
beside it. What was compared, the recording first:

| Line | Tone over noise (dB) | 1–2 kHz | 2–4 kHz | 4–8 kHz |
| --- | --- | --- | --- | --- |
| Muttered (“Babble, babble”) | 0 / 1 | −8 / −5 | −8 / −7 | −10 / −12 |
| Whispered (“Everything has been said”) | 0.5 / −0.4 | −7 / −10 | −8 / −12 | −3 / −6 |
| Screamed (“This is the new shit”) | −0.5 / 1 | 0 / −4 | 3 / 5 | −5 / −3 |
| Growled (“Now it’s you know who”) | −0.2 / 2 | −5 / −4 | −8 / −10 | −10 / −15 |

The bands are in dB against what lies below them. Before this a line had 10 to 16 dB more tone than noise and next to nothing above 4 kHz. That is the
difference between an organ pipe and somebody who is angry.

#### How a text becomes yapping

`slarp/babbel/` decides what one hears of a text: which syllables, when, how high and how loud, and where the orchestra may comment. It knows no
instrument. It takes a voice, moods, the beat and the chord of the moment, and gives rows: a syllable is a glide over three pitches with a mouth that opens
and closes.

| File | Decides |
| --- | --- |
| `letters.slarp` | UTF-8, and which letter or sign a character is |
| `woord.slarp` | Syllables, vowels, stress. Dutch first: `known-stress` lists the words the rules get wrong |
| `tekst.slarp` | Sentences and phrases, tags, \*stars\*, ~tildes~, brackets, quotes, lists |
| `wartaal.slarp` | Gibberish: which sounds and vowels take the place of those that were written |
| `spreker.slarp` | The voice and the moods, and which mood a sentence has |
| `maat.slarp` | Time: stresses, breath, the beat |
| `wijs.slarp` | Melody: accents, six shapes of a sentence, its end, the tune of the voice, the tones of the music |
| `keel.slarp` | The sound of it all |

Does it stress a word wrongly, then add the word and the number of its syllable (from 0) to `known-stress`, and a line to
`slarp/babbel/woord_test.slarp`. `babbel_test.slarp` beside it says what one must hear: a question ends high, a list climbs, a sad line is not slow anger.

The `words` of a mood are its cues: a word, a few words, a beginning (`schurk*`), a word with its sign (`brand!`), or a sign alone (`!` `!!` `?` `?!` `...`,
and `haha` for whoever laughs). One after "niet" or "geen" does not count. Choose words that mean one thing: "weg" is also a road, so the angry one has
`ga weg`. The first mood is the ordinary one. A text can also name a mood: `{boos}Wat moet dat?{} Nou goed.`

#### The workbench

**Try a voice.** Open **Muziekkamer → Babbel** and choose **Klankproef**. Switch between **Het vat** (bassoon) and **De buurvrouw** (oboe) to hear the same
vowels on both instruments. Try **De notulist** (harpsichord) and listen for the pluck in “sa”. Choose **Omslag** to hear one voice change mood. A tag like
`{boos}` overrides the selected mood until `{}` restores it. With **Automatisch**, words and punctuation set the mood of each sentence.

Type your own line and press **Zeg** or Ctrl+Enter (Cmd+Enter also works on Mac). **Zwijg** stops the voice. Choosing a voice or mood replays the line
immediately. An example replaces your text. The examples are `babbelzin` things in `waarden/partituur`.

With **Met z'n tweeën**, the speakers alternate on nonempty lines. Select **1.** or **2.** to set that speaker’s voice and mood. **Muziek** selects the same
backing track as the main sheet. Leaving Babbel stops the voices and keeps the track playing. Without audio, the pen still follows the speech.

The pen (`slarp/scherm/babbelpapier.slarp`) writes down what it hears. Each line has, from top to bottom: the gestures of the orchestra as red notes, and
the name of a mood that begins there; the melody, a stroke for each syllable, heavier with stress, trembling where the voice does; the consonants and the
vowels; and the text, dark as far as it is heard. The consonants are a thick tick for p t k, a thin one for b d, hatching for s z f v, a zigzag for g ch, an
arch for m n ng, a slant for l r w j and three dots for h. A vowel is a round as open and as wide as the mouth. The thick rule is the middle of the first
thing that voice said, the thin ones lie a fifth above and below, so two moods of one voice can be laid under each other. Time runs to the right
(`second_wide`), but never faster than the letters have room. The sheet keeps `most_lines` lines. Those numbers are on the `babbelpapier` in
`waarden/partituur`.

## Layout

```
wereld/        the game as documents: levels, campaign, tracks, numbers. The editor opens this folder
slarp/         all code; see below
art/           Crocotile sources of the models
modellen/      published models, from art/ (never edit), and their pictures in plaatjes/
sfeer/         the map, and in papier/ the letters and pictures of the interface
geluid/        sounds, made by tools/maak_geluid.slarp
klanken/       the pressed samples of the instruments
bibliotheken/  libraries of others, and their licences
tools/         building, publishing models, making pictures and sounds, checking
tests/         tests of the whole game, and of several players
mood/          pictures that give the mood
docs/          these pages; the pictures to compare with in stijl/
```

In `slarp/`, from the top to the bottom. A folder knows only what stands below it here:

| Folder | Is |
| --- | --- |
| `spel/` | The programs. `spel.slarp` is the game, with its frame, and `huis.slarp` goes from the menu to a match to the editor. The robot, and the programs that make pictures |
| `werkbank/` | The editor in the game: its world, its handles, and the door for agents |
| `scherm/` | The screens of the game, a file each |
| `partij/` | The match: the players, what goes over the network, and every module, a file each |
| `toneel/`, `kapel/` | What is seen of a document: models, ground, houses, lights, particles, text in the world. Who plays the music and says the words |
| The parts of the core | The rules. [What is in it](kern.md#what-is-in-it) lists them |
| `boek/` | Reads the documents of `wereld/`: things, words as numbers, places |
| `gastheer/`, `geluid/` | The computer: window, keys, files, network, Steam. The mixer |
| `teken/` | Draws flat, and has what things are made of: paper, letters, pictures, materials |
| `werkplaats/`, `toverlantaarn/`, `ui/` | Libraries that know nothing of the game: the document of the editor with its panels, the renderer, the toolkit |

`basis.slarp` (numbers and lists), `brug.slarp` (what a door is) and `klacht.slarp` (what went wrong while the game goes on) lie below all of them.

## The installers

```sh
tools/maak_installer.slarp            # all of them; the one for macOS only on a Mac
tools/maak_installer.slarp windows    # build/Colvekerels-VERSION-setup.exe
tools/maak_installer.slarp arch       # build/colvekerels-VERSION-1-x86_64.pkg.tar.zst
tools/maak_installer.slarp macos      # build/Colvekerels-VERSION.dmg
```

One command, from a clean clone. It needs `curl`, `unzip` and docker (for Windows alone, `makensis` 3 does too). The one for macOS needs a Mac instead of
docker, as only a Mac can sign and pack.

- **Version**: `slarp/gastheer/versie.slarp`. The game, the setup program, the package and the file names all take it from there; raise it for a release.
- **What goes in**: `tools/bouw_spel.slarp SYSTEM` makes the folder with the game, for any system on any of them (`linux-x64`, `linux`, `windows-x64`,
  `macos-universal`), and that is what you give away. `contents` in that script lists the folders with content and `is-content` the kinds of file that go
  with it.
- **Licences**: `licences` in the same script lists whose work is in the game. Add a line for a new font, sound or library.
- **The icon** is `icon.svg`. `tools/maak_iconen.slarp` draws it in the shapes of each system, in `tools/installer/iconen/`; run it when the icon changes.

### Windows

The setup program speaks Dutch, or English on an English Windows. It installs for one user without administrator rights, puts a shortcut in the Start
menu (and on the desktop when asked) and an entry in Apps, and replaces an older version. Uninstalling keeps the player's progress, hat, settings and
worlds (`%APPDATA%\Colvekerels`) unless they tick the box to erase them. Silent: `setup.exe /S`, and `Verwijderen.exe /S`.

`tools/exe.slarp` gives the program its icon and its name, and says that it has windows of its own: Windows then opens no black one for text beside it.
When the game cannot start it says why in a message of the system.

- **Not signed**: Windows SmartScreen warns about an unknown publisher; choose "More info", then "Run anyway".
- **Hosting**: the setup program does not touch the firewall. A host needs UDP port 24565 open. Windows asks the first time you open a session: allow it
  for private networks. To play over the internet, forward that port in the router, or use a VPN. Who only joins needs none of this, and a Steam game
  needs none of it.
- **Made on Windows too**: in Git Bash, with the folder of `makensis` 3 in `PATH`. The zip of [NSIS](https://nsis.sourceforge.io) will do, without
  installing it. Tried on Windows 11: it installs, the shortcut starts the game, and it takes itself away.

### Arch Linux

```sh
sudo pacman -U colvekerels-VERSION-1-x86_64.pkg.tar.zst
```

The game is then in the menu, and `colvekerels` starts it; `sudo pacman -R colvekerels` takes it away. Progress, hat, settings and worlds are in
`~/.local/share/Colvekerels`, the same place as when the game runs from source, and stay. The recipe is `tools/installer/arch/PKGBUILD`. The package is
not signed, and a host opens UDP port 24565 in the firewall by hand.

### macOS

A disk image: open it and drag the game to Applications. It takes macOS 15 and a chip that traces rays, an M3 or newer. Progress, hat, settings and
worlds are in `~/Library/Application Support/Colvekerels`, the same place as when the game runs from source. A newer version replaces the app and leaves
them alone.

- **Signed without a certificate** (ad hoc), because an Apple chip runs nothing unsigned. macOS does not know who made it, so it stops the game the first
  time. The player opens System Settings, Privacy & Security, and chooses "Open Anyway"; `tools/installer/macos/Lees mij.txt` on the image says so. Only a
  paid Apple developer account takes that step away.
- **Never run on a Mac yet**: the game for macOS builds on every system, but nobody has started it, and the window (`slarp/toverlantaarn/metal.slarp`,
  "the window") is new.
- **In the app** the program is `Contents/MacOS/Colvekerels`, and everything else, the libraries too, lies in `Contents/Resources`, where
  `slarp/gastheer/thuis.slarp` lets it look.

### Players of version 0.5.1 and before

Those kept what they remember in another folder. The game copies that to its own the first time that it starts, and notes that in `overgenomen.txt`
there. The old folder stays as it was. `slarp/gastheer/bewaard.slarp` knows where it is.

## How the parts fit together

The game is one program, `colvekerels`, and libraries that it loads at the first call. Each compiles on its own, so no part has to fit in the tables of
the compiler together with another one.

| Library | From | Holds |
| --- | --- | --- |
| The program | `slarp/spel/spel.slarp` | The host, the match, the stage, the screens of the game |
| `kern` | `slarp/kern.slarp` | The rules, the voices, the conductor, the physics |
| `toverlantaarn` | `slarp/toverlantaarn/bibliotheek.slarp` | The renderer. It knows Vulkan and Metal |
| `geluid` | `slarp/geluid/bibliotheek.slarp` | The mixer, and the engine of the music |
| `werkplaats`, `scherm`, `muziekblad` | `slarp/werkplaats/` | The document of the editor, its panels, its music sheet |

`parts` in `tools/bouw_spel.slarp` is that list. Each library has a door, one list of the functions that others may call: see
[How it fits together](kern.md#how-it-fits-together). SDL asks for sound on a thread of its own, always under the lock of its stream, and the game takes the
same lock. Beside that, only the lantern has a thread, which makes the pipelines of its shaders (`slarp/toverlantaarn/ahead.slarp`). The rules, the match and
the stage run on one thread. Work that takes long can use lanes (`threads.slarp` of Slarp), which are done when the call returns, as the painter of the
models does (`slarp/toneel/verf.slarp`).

Who may know whom goes one way, down the table of [Layout](#layout): the match knows the stage, and the stage knows nothing of the match. The core knows
neither. `tools/keur_naden.slarp` checks it, for every include and every call.

What goes wrong while the game can go on is told with `Klacht.tell!`: a file that is not there, a key that a kind lacks. It goes to stderr, and an agent in
the editor can ask for it.

A match begins with a document. `slarp/partij/partij.slarp` reads the level, tells every module that is in its `rules` to set itself up, lets the stage
build the place, and then runs them all 60 times a second, in the order of its list.

### How to make a new module

A module of a match is one file, `slarp/partij/NAME.slarp`, with a defmodule of that name with a capital. `slarp/partij/knal.slarp` is the smallest
example, with its test beside it; `ballen.slarp` is a larger one. Cut a long module in files by what they do. The rules go in the core, with a test of their
own: read [kern.md](kern.md) for that. The module does what is around them.

**Its line.** Add it to `Deel.parts` in `slarp/partij/partij.slarp`, at its place in the tick: the module, the name of its thing under `rules` (`""` for a part that
every match has), and which of these it has. `slarp/partij/deel.slarp` tells them in full.

| Function | When |
| --- | --- |
| `setup! [&shelf &level thing &lamps]` | Before the level is built: read the numbers, load the molds |
| `level! [&level]` | The level is built and its document still open |
| `begin! []` | The level stands, and all that is solid in it |
| `hands! []` | 60 times a second, before all ticks, from the last part to the first: what the player just pressed |
| `tick! []`, `late! []` | 60 times a second; and the same after all ticks |
| `frame! []` | Before each picture |
| `tell-all! [peer]`, `left! [peer]` | On the host: somebody new has the level; a player is gone |
| `end! []` | The match is over. Nothing of the module may stay on the stage or in its lists |
| `forget! []` | Another session begins: what it kept for the next match goes too |

**Its numbers.** Add a kind for it to `wereld/soorten.slarp` (`group module`), with a default and a line of help for each key. Then the editor shows it. A document
cannot be kept, so `setup!` reads all of it into rows and lists: `(Boek.plain-row b thing (Tuning.names))` for a defrow, and `Boek.real`, `Boek.word`,
`Boek.numbers` and `Boek.pairs` for one key. `Boek.part` finds a part by its kind and `Boek.named` by its name.

**What it shows.** A thing that comes and goes in a match has a *mold*, a thing in `wereld/waarden/`:

```clojure
(Stuk.load! shelf &(str "waarden/torens") lamps)            ; in setup!
(let [node (Stuk.make! word Toneel.WORLD &place)] ...)      ; one of it, there
(Toneel.find node (Woord.of "Mond"))                        ; a part of it, by its name
(Toneel.free! node)                                         ; away
```

`Toneel.place!`, `show!` and `tint!` change it. A tint is light, so write `(Stof.light x)` for a colour as on a screen. `Beeld.own!` gives one thing paint
of its own, `Vuur.burn!` changes its light, `Deeltjes.burst!` and `flow!` start its particles, and `Opschrift.hang!` hangs text in the world. `Stuk.shapes!`
and `Lichaam.stand!` make it solid, and `Lichaam.remove!` ends that. What stands in the level is found with `(Baan.every "startplek" i body)`.

**What it tells.** Everything that happens in a match is a message in the one list of `slarp/partij/berichten.slarp`, with who hears it:

```clojure
(here WorldBlast [pos Basis.Vec radius Float64] Kolvers.blown! Ballen.blown!)   ; stays on this computer
(host Boomed [at Basis.Vec by Int] Knal.boomed!)                                ; the host tells everybody, itself too
(ask KnalAsked [way Basis.Vec] Knal.asked!)                                     ; anybody asks it of the host; Net.sender is who
```

A message goes with `.say!`, `.tell!` or `.ask!`. The host keeps its things and tells each change; `tell-all!` tells all of it to who comes late, with
`.tell-one!`. Words travel as numbers: `(Woord.of "nekker")`. What goes many times a second and may get lost is a stream, at the end of that file. The lists of
effects, stings and the agenda name a message in their own way: `mob.hit` is MobHit (`slarp/partij/nieuws.slarp`).

**Who else.** Call another module by its name: `(Kolvers.eye-height &k)`. It may not be in the match, so its functions give a calm answer then, and yours
should too.

**Hands.** Ask `(Handen.pressed? Handen.OTHER)` in `hands!`, and call `Handen.use-up!` when you do something with it, so that a menu comes before a stroke. A
new key is a line in `slarp/gastheer/handen.slarp` and a text in `label` of `slarp/scherm/besturing.slarp`; then it is on the page *Besturing*, where a player
can rebind it. So never check for a fixed key code, and never write a key in a text: `{jump}` in a line of `Toets.line!` or on a `lesbord` shows the key that
is bound to it. The line also has the context of the action (`ALWAYS`, `BUILDING`, `WAVES`): two actions whose contexts do not overlap can share a key.

**Time and chance.** `Klok.STEP` is a tick, `Klok.ticks` counts them, `Klok.frame` is the time of a picture. While the menu stops a match both stand still, and only `Klok.real`, the time of the player, goes on: for a screen, the pointer and the music. Nothing looks at another clock. Chance in the game
comes from a die of the host (`Kans.Die`); what only looks or sounds different may draw its own.

**Prove it.** Write `NAME_test.slarp` beside it. `slarp/partij/stil.slarp` plays a whole match without a screen, in a second or two:

```clojure
(Stil.play! "proefbaan") (Stil.look! 0.0 -0.3) (Stil.press! Handen.OTHER) (Stil.run! 2.5)
```

`tools/slarp test slarp/partij/knal_test.slarp` runs one, with the libraries of `build/dev/`. What several players must see the same goes in `tests/samen/`.

## The Slarp core

The rules are a library, `kern`, that each computer has once. [kern.md](kern.md) says what belongs in it, how a part and its door look, how to add a rule, and
[what is in it](kern.md#what-is-in-it). To work on one part you need no game:

```sh
tools/slarp check slarp/torens/torens.slarp            # what is wrong, in a moment
tools/slarp test slarp/torens/torens_test.slarp        # its tests
tools/bouw_spel.slarp --toets torens aanvoer           # the tests with one of these words in their path
tools/bouw_spel.slarp                                  # the game with it
```

The version of Slarp that `tools/slarp` fetches stops at 4 MB of machine code in one program, and the game is larger than that. So the script gives it 8 MB before it builds
it, and calls the result `-ruim`. That can go once Slarp itself has the room.

## The lantern

The *toverlantaarn* (magic lantern) is our own renderer: a ray tracer in compute shaders. It draws everything, straight to the window: the 3D world, and
the screens over it. It is made for this game only: it knows our materials, our hours and our fog, and nothing more general.

On Linux and Windows it needs a GPU with Vulkan 1.3. Hardware for ray tracing makes it faster, but it does without: see
[Without hardware for rays](#without-hardware-for-rays). On a Mac it does need that hardware: an M3 or newer with macOS 15 or newer. When it cannot start,
the game says why and ends.

- **Tried on Linux, and on Windows 11** with an AMD Radeon in the processor, without hardware for ray tracing; on NVIDIA mostly.
- **A program without a window hangs in wine 11** at its first call to Vulkan, before any of our code. So `replay.slarp` built with `--target windows-x64`
  needs a call to `GetDesktopWindow` in front to run there.

### What is in the way of the camera

`(Toneel.thin! thing Toneel.THINS-NEAR)` lets a thing, with all that hangs on it, give way to the camera: close by it thins out. `THINS-AHEAD` also opens a
hole in it in the middle of the picture, as far as `Kijker` says. The kolvers have it, and the numbers are those of the `kijker` in `waarden/kolver`. In
`shaders/thinning.slarp` every pixel shows either the thing or what is behind it, by a pattern that differs in each frame and has all its steps in any 3 by
3 pixels; `taa` makes glass of that. What can thin out is drawn by the shader for things with holes, `see-cut-out`. Only the camera looks past the thing: rays for light, shadow and mirrors meet
all of it.

### On a slow GPU

`slarp/toverlantaarn/budget.slarp` keeps a slow GPU up to speed. The picture setting (a `beeldstand` in `waarden/beeldstanden`) says how many GPU
milliseconds a frame may take: `most_time`. When it takes more, three things happen, in this order:

1. The lantern economises: it traces fewer rays in a frame, and leans more on earlier frames. That takes a tenth to a fifth off, and hardly shows. The
   shaders know it as `F.economy`.
2. It renders the world in fewer lines, down to `least_lines`. `taa` accumulates the frames at the resolution of the window (temporal upscaling), so it
   stays sharp for long: see [Sharp in fewer lines](#sharp-in-fewer-lines).
3. It goes below `least_lines`, down to 360, but only when a frame would otherwise take more than `worst_time`. That is 24 ms, for 40 frames per second.

The setting *Hoog* puts a sharp picture first: it keeps 1080 lines as long as a frame takes no more than 33 ms, for 30 frames per second. *Laag* and *Midden*
put speed first, with 720 lines and 24 ms.

When there is time left it goes back up the same way. A change in lines resets the history of the shadows, reflections and indirect light, but not that of
the image or the fog, so it hardly shows.

A GPU with little to do lowers its clock, and then the same frame takes it up to four times as long. So a long time only counts when the GPU is at work for
at least half of the frame. Keep that in mind when you measure in the game: at 25 frames per second an RTX 4070 seems to need 18 ms for what takes it 4.

What economising means, in the order of the passes:

| | In full | To economise |
| --- | --- | --- |
| Points of the irradiance cache | settled ones once in 4 frames, 2 rays | once in 8 frames, 1 ray |
| Shadow rays for the point lights | 2 for every pixel | 1 |
| Shadow and contact rays | in every pixel | blocks of 8 by 4 pixels take turns |
| Rays of a screen probe | 64 | 32, the other half in the next frame |
| Froxels of the fog | all | a quarter |

The blocks take turns in the order of the Thue-Morse sequence (`has-turn` in `slarp/toverlantaarn/shaders/common.slarp`). Every other frame would not do:
the subpixel jitter of `taa` also goes by the number of the frame, so a pixel would only ever sample one half of itself. A pixel without a history always
gets its ray.

### Sharp in fewer lines

What lies over the world, as the numbers and the letters of the screens, is always drawn in the pixels of the window. The world is not, nor are the letters in
it, such as those of a board or a name. Three things keep those sharp:

- **Paint and letters have the detail for half a pixel of the window** (`detail_angle` of the frame), however few lines are rendered. A level of a texture that
  fits the rendered pixels is a blur that no later pass can undo. Every frame looks at another place in each pixel, so finer detail does not shimmer.
- **`taa` weighs the rendered pixels by a narrow bell** (`NARROW`), and a frame without one close to a pixel of the window counts for little there.
- **`tonemap` sharpens** (`crisp`), more so the more the picture is made larger.

Measured over seven shots of four levels in a window of 1600 by 900, with software rays and the lighter ways, against the same shots drawn in 3200 by 1800 and made
smaller. The error is the RMS in steps of 1/255. Detail is how much there is of what differs from one pixel to the next, as a share of that picture.

| Lines rendered | Error before | Error now | Detail before | Detail now |
| --- | --- | --- | --- | --- |
| 900 | 2.7 | 1.5 | 70% | 104% |
| 720 | 3.7 | 1.9 | 54% | 94% |
| 720, camera moving | 4.6 | 3.7 | 49% | 77% |
| 540 | 4.8 | 2.6 | 38% | 81% |

It costs 1 to 3% of a frame on an RTX 4070. A picture that stands still differs a little more from one frame to the next: 0.55 in place of 0.40 at 720 lines.

### Lighter ways

For four things the lantern has a second, lighter way. The player picks them one by one on the sheet *Beeld* of the start menu and of the menu of a match
(`slarp/scherm/beeldblad.slarp`); the first way is the default. Each is a key of a `beeldstand`, for who chose nothing, and one of the last four numbers
of `DRAW`. `slarp/scherm/beeldstand.slarp` puts the two together.

| Key | What the player reads | In place of | What one sees of it |
| --- | --- | --- | --- |
| `shadow_maps` | Schaduw: *Kaarten* | shadow rays from every pixel, and the denoiser for them | the shadow of a lamp that moves is a few frames late |
| `cached_bounce` | Strooilicht: *Onthouden* | the screen probes and `final_gather` | less shade in small corners |
| `quarter_mirrors` | Spiegeling: *Een op vier* | a reflection ray in every pixel | small reflections are vaguer |
| `coarse_mist` | Mist: *Grof* | 160 by 90 by 96 froxels, now 112 by 64 by 64 | hardly anything |

- **Shadow maps** (`shadow_maps.slarp`, `shaders/shadow_maps.slarp`). The 32 lights that matter most here each have an octahedral map of how far they shine
  in every direction. `shadow_map` traces 4 parts of 64 by 64 rays in a frame, first those of what moved, and all of a light that is new. A light beyond
  the 32 shines without shadows. The sun has three maps around the camera, 24, 96 and 384 metres wide, that are drawn with triangles; the two wide ones
  take turns. A lookup compares with the distance that the plane of the surface has at that texel, so a surface does not shade itself, and it looks for
  what is in front to know how soft the edge is. On a Mac nothing here rasterises, so there it stays with rays.
- **Cached bounce** (`read-cells!` in `shaders/cache.slarp`). The cells of the irradiance cache also remember the light that comes to them, and from where. Every
  pixel reads that, and takes some screen-space shade for what is smaller than a cell. The cells further off are four times as coarse, because now they are
  only there for the bounces.
- A pass that comes in two versions is one function with two shaders around it (`update-cells!` and `update-cells-by-maps!` in `shaders/cache.slarp`), which
  give it a `How`. That is known when the shader is made, so each has only the code of its own way. A choice at run time in the same shader made the default
  slower.

On a GPU without hardware for rays the lighter way is the default for all four, as `Lamp.software-rays` says at the start (`Beeldstand.slow-rays`). With the finest
ways such a GPU is left with so few lines that the picture is a blur: in a window of 900 lines a Radeon in a Ryzen 7 5700G went down to 360 to 470 lines, and
with the lighter ways it keeps about 700. What the player picks still goes first, and a game with `--vast` and the picture tools keep to the finest ways.

GPU milliseconds for one frame, output 1920 by 1080, the mean of ten shots of five levels, or of four on the Intel, without and with all four:

| | Without | With |
| --- | --- | --- |
| RTX 4070, 720 lines, hardware rays | 2.2 | 1.5 |
| RTX 4070, 720 lines, software rays, economising | 3.2 | 1.6 |
| RTX 4070, 1080 lines, software rays, economising | 5.6 | 2.6 |
| Intel UHD 770, 544 lines, software rays, economising | 79 | 44 |
| Intel UHD 770, 360 lines, software rays, economising | 54 | 33 |

Against an image with very many rays the RMS error of all four together is 1.4 to 6.8 in steps of 1/255 over those shots, no more than that of economising
with rays. Judge them with `LICHTER=alles tools/toon_sfeer.slarp /tmp/licht`, beside the sheet without `LICHTER`.

### Without hardware for rays

On a GPU without Vulkan ray query, such as a GTX 1060 or 1650, the shaders trace the rays themselves (`walk` in `shaders/rays.slarp`). `bvh.slarp` builds the
hierarchies for that on the CPU: one for every mesh when it is loaded, and three over the instances for every frame in which something moved, which costs
about 0.7 ms in a match. `Device.software-rays?` tells that it is so, and then each pass takes the `.soft` version of its shader (`deftraced`). Such a GPU always economises.

`TOVERLANTAARN_SOFTWARE_RAYS=1` in the environment does this on any GPU, for the game and for `replay`. The image is the same but for rounding: an RMS
difference below 0.3 in steps of 1/255.

- **The stack of a ray is a private array and not `shared` memory.** A workgroup of 64 rays with shared stacks takes 12 kB of it, so only a few run at a
  time. That cost an RTX 4070 a tenth of the frame and an Intel UHD 770 a third.
- **That stack cannot overflow.** The builder gives a hierarchy balanced splits where the best ones would need more than half of it (`MOST-WAITING`).
- **Every place in a shader that traces a ray has a copy of the whole traversal in it.** So `cache_update` and `direct_light` trace their shadow rays in a
  loop. In `fog_scatter` and `reflection` a loop was slower.

### What it costs

GPU milliseconds for one frame, output 1920 by 1080, the mean of ten shots of five levels, on an RTX 4070 (`replay` with `passes` 0). *Before* is the version
without all of this; without hardware rays it did not run.

| Lines rendered | Before | Hardware rays | Hardware rays, economising | Software rays |
| --- | --- | --- | --- | --- |
| 1080 | 4.0 | 3.8 | 3.3 | 5.8 |
| 720 | | 2.3 | 2.0 | 3.3 |
| 544 | | | | 2.6 |

The slowest shot takes about 1.6 times the mean. An Intel UHD 770, which is in the processor, takes 79 ms at 544 lines and 54 ms at 360, over four of the
shots and with all that lies on the screen: too slow to play, but with the [lighter ways](#lighter-ways) it comes near.

**Nobody has tried it on a GTX card yet.** A GTX 1650 has about a tenth of the arithmetic of the 4070 on paper, and about a quarter of its speed in games.
So it should take some 14 to 32 ms at 720 lines, and 11 to 25 ms at 544. That is an estimate and not a measurement.

From before all this, an M4 Pro (20 cores) in low power mode, level Stroe, output 3456 by 2160:

| Lines rendered | GPU time |
| --- | --- |
| 2160 | 67 ms |
| 1200 | 33 ms |
| 1080 | 27 ms |
| 900 | 21 ms |
| 720 | 18 ms |

The same Mac in low power mode, with a virtual machine at work beside it, level Wiron, economising, with strict math in the shaders and with the
[loose math](#loose-math-on-a-mac) of now. `replay` with `passes` 0:

| Lines rendered | Output | Strict | Loose |
| --- | --- | --- | --- |
| 1440 | 3440 by 1440 | about 130 ms | 56 ms |
| 1080 | 3440 by 1440 | | 35 ms |
| 720 | 3440 by 1440 | 57 ms | 19 ms |
| 360 | 3440 by 1440 | 33 ms | 11 ms |
| 1080 | 3456 by 2234 | | 26 ms |
| 720 | 3456 by 2234 | | 18 ms |

**Low power mode** holds the GPU of that Mac at about half its clock. Look at `pmset -g | grep powermode` (1 is low) before you compare times.

### Loose math on a Mac

`metal.slarp` has Metal compile the shaders with the math mode *relaxed*: it may do a product and a sum in one step, and change the order of a sum, but it
still knows what is infinite and what is no number. Strict math made a frame take two to three times as long. `tonemap` and `taa` suffered most, and those
cost the same in any number of lines, so the lantern went down to 360 lines and the picture was a blur.

Noise cannot do with loose math: see `chance-at` in `shaders/common.slarp`. What is `precise` there stays strict, step by step. The Slarp of `COMMIT` cannot
say that to Metal yet, so `tools/slarp` applies `tools/slarp-metal.patch` to it. `metal_test.slarp` fails when that is gone. Slarp does it by itself since
`e8a2193`: take the patch out when `COMMIT` is that one or later.

### The passes

Shadows, reflections and indirect light are all ray traced. Every point light casts shadows; there is no limit to how many. The passes are in
`slarp/toverlantaarn/shaders/`, and each says at its head what it does. `record-passes!` in `lantaarn.slarp` lets those that do not need each other run at the
same time, because near its end a pass only waits for its longest rays. So they do not run in quite this order:

0. **Wind.** `wind` bends the plants: it writes the instance transforms before the TLAS is built, so a gust moves the shadows too.
1. **G-buffer and direct light.** `visibility` draws the scene the ordinary way, but writes only which triangle is in every pixel, and `gbuffer_visible`
   finds the surface that goes with it. It is the one pass that rasterises. On Metal `gbuffer` traces primary rays instead. `light_grid` culls the point
   lights into a world-space grid. `direct_light` shades with the point lights and the sun or moon, with two shadow rays per pixel for the point lights.
   `shadow_temporal` and `shadow_filter` denoise the shadows and not the light, so fire flickers at once.
2. **Global illumination.** `probe_place` puts a screen probe in every tile of 16 by 16 pixels, and up to 8 adaptive ones where a tile has surfaces that its
   probe does not cover: leaves, a railing, the frame of a painting. `probe_trace` traces 64 rays per probe. Their hits look up a world-space irradiance
   cache (`cache_evict`, `cache_update`), whose points are lit from the cache in turn, so light bounces without a limit. A point is lit at the position where
   it was last looked up, so one that lies half under a bank gets the light of the half in view. `probe_filter` projects each probe onto L1 spherical
   harmonics. `final_gather` interpolates the probes for every pixel, and traces one short contact ray for geometry that is too close for a probe to know:
   the kerb, the foot of a pin. What that ray hits replaces the radiance that the probe has for its direction; `contact_shade` of the hour is the weight of
   it.
3. **Reflections.** `reflection` traces them for wet stone and water, and `reflection_denoise` denoises them.
4. **Volumetric fog.** `fog_ground` keeps a map of the height of the ground, smoothed over some metres, and the fog of the hour lies on that: deep in a
   ditch, thin on the dike beside it. `fog_reach` finds how far one can see through each column of froxels, and what lies behind that is not lit.
   `fog_scatter` fills a froxel grid with that fog, the fog of the bog, and the sand that blows off the dunes, lit by the sun or moon, the point lights and
   the indirect light. The colour that the hour gives its fog tints the light of the sky; by a lamp fog is white, or amber on blue turns olive. The
   indirect light and the amount of sand upwind vary slowly, so they have a grid of half the resolution (`fog_indirect`). `fog_integrate` integrates
   along the view rays.
5. **Composite and post-processing.** `composite` puts it together and `transparent` blends smoke, sparks and letters over it. Then `taa`, `bloom` and
   `tonemap`, which also sharpens, and has the colour grade, the vignette and the film grain.
6. **The painting**, only during a talk with a guide. `painting_sketch` takes the colour of each surface with little of its light, and finds the lines of the
   ink. `painting_wash` runs it together into strokes, at half the resolution. `painting` lays that on parchment, with the bands, the gold and the ink. At
   2560 by 1440 the three took about 3 ms of an RTX 4070.
7. **The screens.** `teken` draws the flat shapes of `slarp/teken/` over the picture, at the resolution of the window, and `teken_waas` blurs what lies
   under the frosted glass of the editor.

Two things in `shaders/materials.slarp` have depth without geometry. Behind a window lies a room (`room-light`, interior mapping): the ray goes on through the leaded
pane into a box with a candle, curtains, and in one of twelve somebody in front of the light. And within some six metres of the camera grass is short turf
(`turf`), blades one texel wide that the ray is followed down between.

The weather is in `shaders/weather.slarp`: one wind for everything, and the cloud shadows, which are part of every evaluation of the sun (`sun-light`).

Sources: Lumen for screen probes in front of a world-space cache
([Wright and others, 2022](https://advances.realtimerendering.com/s2022/SIGGRAPH2022-Advances-Lumen-Wright%20et%20al.pdf), and its forerunner on
[radiance caching, 2021](https://advances.realtimerendering.com/s2021/Radiance%20Caching%20for%20real-time%20Global%20Illumination%20%28SIGGRAPH%202021%29.pptx));
Heitz, Hill and McGuire's *Combining Analytic Direct Illumination and Stochastic Shadows* (2018) for denoising only the shadows; Wronski's *Volumetric
Fog* (2014) for the froxels.

### The code

- `slarp/toverlantaarn/device.slarp` is the interface to the GPU for everything else here. It passes each call on to `vulkan.slarp` or to `metal.slarp`, by the
  system it runs on; both are always compiled, so an error in one shows on any computer. `objc.slarp` lets Slarp call the Objective-C frameworks of macOS.
- `scene.slarp` holds the scene on the GPU, `particles.slarp` simulates the particles, `bvh.slarp` builds hierarchies for rays in software, `shadow_maps.slarp`
  chooses which lights have a map and which part of it is next, `budget.slarp` decides how much to render, `teken.slarp` takes the flat shapes, `vakken.slarp` finds which parts of the picture have any, and
  `lantaarn.slarp` records the passes.
- The shaders are Slarp too, in `shaders/`: a function with `defkernel` around it (docs/gpu.md of Slarp). The compiler makes them with the rest of the
  lantern, as SPIR-V for Vulkan or as the text of a Metal shader, so there is no tool or file for them. `shaders/alle.slarp` lists the name of each pass and
  the shader that it runs. macOS compiles the text the first time the game runs (some seconds), and caches it.
- `blocks.slarp` lists every struct that the CPU and the shaders share, once. A shader reads its fields by name, `(.sun_dir f)`, and the CPU fills it in with
  `put!`. `ruis.slarp` is the blue noise.
- With Vulkan the driver compiles each shader once more, for this GPU, which takes some 2.5 seconds of one processor. `ahead.slarp` begins with all of them on
  all processors as soon as the lantern opens, while the game builds its level, so the first picture hardly waits. `vulkan.slarp` keeps the result in
  `colvekerels.pipelines`, in `%LOCALAPPDATA%` or `~/.cache`, for the next time. You can always delete that file. A shader that is `rare` in
  `shaders/alle.slarp` waits until a picture asks for it.
- The stage (`slarp/toneel/`) sends the lantern what is there and what changed, through one function, `Lamp.send!`.

**A new material** is a number that both sides know: in `slarp/teken/stof.slarp`, and with its look in `shaders/materials.slarp`. Its block is in `blocks.slarp`.

Alpha testing is expensive: the ray query has to stop at each candidate hit and sample the texture. So `partition-triangles!` in `scene.slarp` splits a mesh
into an opaque geometry and one with the triangles that have transparent texels (`cutouts.slarp` finds them), and a mesh without those costs nothing extra.

### Working on it

```sh
tools/bouw_spel.slarp --zo-nodig   # after a change in the lantern, its shaders too: some 6 seconds
tools/toon_sfeer.slarp             # the sheet of all levels
```

The whole scene goes through that one function, so it can be captured: `--bal=PATH` writes a level to a file, and `replay` renders it without the game, which
makes a change to a shader visible in seconds. It prints the GPU time of each pass. Metal only times passes that wait for each other, so a frame takes
longer then; with `passes` 0 it times the whole frame without that.

```sh
tools/slarp com slarp/toverlantaarn/replay.slarp -o build/dev/replay
build/dev/colvekerels --solo --ruleset=stroe --bal=/tmp/stroe.bal --quit-after=5     # some 330 MB
build/dev/replay /tmp/stroe.bal /tmp/stroe.ppm
```

`replay` with its shaders is compiled in a second. The head of `replay.slarp` has the numbers that may follow. `slarp/spel/kijk.slarp` flies through a capture.

**Is the indirect light right?** `shaders/reference.slarp` is a path tracer for it, without probes or cache: 16 paths per pixel of up to 12 bounces, for as many
frames as you ask. That is far too slow for the game, but it is what `final_gather` should converge to. `replay` with `reference` renders it and prints the
RMS error against it, so a change can be judged by a number:

```sh
replay LEVEL out.ppm 0 64 1600 900 8 1600 900 1 96      # render the reference too, 96 frames of it
replay LEVEL out.ppm 0 64 1600 900 8 1600 900 1 -1      # measure against the one that is there already
replay LEVEL out.ppm 0 64 1600 900 8 1600 900 1 -1 40   # the same, with the camera moving 40 mm a frame
```

Debug view 8 is the indirect light alone; 0 is the final image. The error is the same to about 0.01 every time you run it. The GPU times are not: run the old
and the new version in turns, a few times over, to compare those.

The RMS error over eight shots of four levels, in steps of 1/255:

| | One frame | One frame, camera moving | Average of 16 frames |
| --- | --- | --- | --- |
| One probe per tile, contact shade as a grey factor | 8.0 | 7.5 | 6.2 |
| As it is now | 4.4 | 4.6 | 4.4 |

Most of what is left is at the edges of leaves and grass, and where a flame stands close to a wall. Three things made the difference, in this order: a pixel
whose history is rejected searches the neighbourhood for a valid one before it starts again; adaptive probes; and a probe that corrects its spherical
harmonics with the irradiance for its own normal, because L1 alone made sand under a blue sky too red.

## What is kept of a match

To tune the game by what really happened, every computer writes a file for each match that it played, in `user://logboek/`. It is JSON, about 1 to 3 KB, and
its name has the moment and the level: `2027-01-01-213015-042-veldtochten-wiron-duinen.json`. `slarp/partij/logboek.slarp` writes it when the match is won or
lost, or when somebody leaves it after the first flood began. A match without waves or nests leaves nothing, and neither does one that an agent began.

**The folder never takes more than 5 MB**, which is some 1200 matches: before a new file comes, the oldest go (`slarp/gastheer/archief.slarp`). A file counts for the
blocks of 4 KB that it takes on a disk. Only files with such a name are counted and removed, so your own notes can lie there. The limit is `MOST` in the code and no
key of a document, because a guest plays with the documents of the host. The folder can be emptied at any time.

Nothing of it is sent anywhere, and there are no names of players in it.

| Key | Is |
| --- | --- |
| `format`, `game`, `when` | 1, the version of the game, and the end of the match in UTC |
| `level`, `level_sum`, `numbers_sum` | The level. The sums are of its document, and of the numbers of the game: strokes, spirits, towers, growth and the defaults. Only matches with the same ones had the same game |
| `kind`, `campaign`, `peil` | `bestorming` or `verdediging`; the campaign, or `""`; the difficulty with its `hardness`, `crowd` and `rest` |
| `host`, `from_start`, `trial` | Whether this computer was the host; whether it was there before the first flood, as else it has seen only a part; whether it was tried from the editor |
| `end` | `gewonnen`, `verloren` or `verlaten` |
| `seconds`, `players`, `waves`, `wave` | From the first flood to the end, without the time that the menu stopped it; the most players at once; how many waves or nests there are, and which one it was |
| `lives`, `lives_max`, `coins_left` | What was left at the end |
| `rounds` | Each flood, or sortie: `at` and `seconds`, its `wave`, `players`, how many spirits `came`, were `felled` and `leaked`, and the `lives` and `coins` at its end |
| `nests` | Each nest that broke, and when |
| `spirits` | For each kind how many `came`, were `felled` and `leaked`. Here nests and sleepers count too |
| `towers`, `towers_did` | For each kind how many were `built` and `sold`; and for each the `hits`, `damage` and `felled` |
| `coins` | What came and went, by the reason |
| `kolvers` | Each player: `me` for who sat at this computer, `class`, `level`, and in `did` for each stroke or other source how many balls were `struck`, and the `hits`, `damage` and `felled` |

`damage` is that of the blow, also where the spirit had less health left. Who plays with friends has the same match on each computer: take those with `host` true when you
lay folders together.

Some questions, with [jq](https://jqlang.org), in that folder:

```sh
# how often each level was played and won, and how long it took, for each difficulty and set of numbers
jq -rs 'group_by([.level, .peil.name, .numbers_sum])[] | [.[0].level, .[0].peil.name, .[0].numbers_sum, length,
  (map(select(.end == "gewonnen")) | length), (map(.seconds) | add / length | round)] | @tsv' *.json
# what the strokes do: struck, felled, damage
jq -rs '[.[].kolvers[].did | to_entries[]] | group_by(.key)[] |
  [.[0].key, (map(.value.struck) | add), (map(.value.felled) | add), (map(.value.damage) | add | round)] | @tsv' *.json
# where it was lost: difficulty, players, nests broken, which flood, and how many came in it
jq -r 'select(.end == "verloren") | [.when, .peil.name, .players, (.nests | length), (.rounds | length), .rounds[-1].came] | @tsv' *.json
```

## Network model

One player hosts and has authority over the world; playing alone is a host without guests. Guests talk only to the host. Each computer moves its own
kolver and streams it to the host, so movement answers at once. The host rolls the balls, walks the spirits and streams them down; guests draw them, and
each other, a tenth of a second in the past and interpolate. What comes to rest is told once, in a message that arrives, so everybody agrees on where it
stopped.

There are two ways to tell something, and both are lists in `slarp/partij/berichten.slarp`: messages, which arrive and in order, and streams, which may get
lost. Who comes late gets the level as the host has it, and then everything that is there now.

A session can hold several matches, one after the other (`Sessie.travel!`). The host numbers them, and every packet carries the number of the match it was
sent in. A packet of another match is dropped, so nothing left over from the old one reaches the new. What a guest sends while it still loads is kept and
goes out when it is ready.

**Two ways in.** Over an address and a port, by UDP (`slarp/gastheer/udp.slarp`). The host's firewall must let port 24565 through, and over the internet the
router must forward it; for a playtest a VPN is the simplest. And over Steam (`slarp/gastheer/steam.slarp`), by Valve's relays: the host opens a room for
friends only that carries its Steam id, and a guest who enters the room, by invite or by code, connects to that id. The host turns away who is neither in the
room nor a friend. The game starts Steam when the menu shows; `--solo`, `--host` and `--join` leave it alone until then.

The app id is 480, Valve's public test app, until the game has its own. All who try out Steam share it, so our rooms carry a mark. It will do for
playtests; a release on Steam needs an id of our own.

A guest with another version than the host is sent back to the menu with a line that says so. The editor is another sort of room than a match, and nobody
comes in the one by the invitation of the other.

Movement is trusted from who moves. That is right for co-op among friends and would have to change for anything competitive.

## Tests

```sh
tests/alles.slarp                    # everything, side by side
tests/alles.slarp samen/ kolver      # only the tests with one of these words in their name
tests/alles.slarp --lijst            # the names
```

It builds the game when `slarp/` changed, runs the tests, and prints a line as each one ends, with where its log is. They need no window and no sound card.

| Name | Is |
| --- | --- |
| `PART/NAME` | `NAME_test.slarp` in that folder of `slarp/`: functions called `test-…`, of one part of the core, or of a module in a whole match without a screen |
| `samen/NAME` | One of `tests/samen/`: a host and its guests, each a program of its own. They must see the same |
| `level/NAME` | The whole program plays that level for a moment |
| `naden`, `namen`, `stijl` | `tools/keur_naden.slarp` (who knows whom, and whether every key and rule of the documents has a reader), `tools/keur_namen.slarp` (is every named file there) and `tools/keur_stijl.slarp` (the rules of the art direction) |
| `tweemaal` | The same match twice, to the last digit |
| `werkplaats_mcp` | The server for agents |

A new `*_test.slarp`, a file in `tests/samen/` and a level are found by themselves.

- **Time goes by ticks.** A test is as fast as the computer, and a busy one changes nothing. So nothing in the game may look at the clock of the wall, and the
  chance that decides something comes from the seed. `tweemaal` checks both.
- **The players of a `samen` test take turns**, tick by tick. `tests/samen.slarp` tells how to write one: `(host! "stroe")`, `(join!)`, `(run! 2.5)`, and
  `(tell "lives" (Golven.lives))`, which must be the same for whoever tells it. `(lose! 0.25)` loses a quarter of the packets.
- **The few that go by the clock** are whole programs that wait for each other: `samen/steam`, with a stand-in for Steam, and `werkbank/samen`, for the
  editor. They run last, with nothing beside them.
- **Expectations follow the documents.** A test should read what a tower costs, so that tuning does not break it.
- `ALLES_JOBS` is how many run at once, `ALLES_LIMIT` how many seconds one may take (240), and `ALLES_LOGS` the folder of the logs.
- **What passed leaves nothing behind.** The logs go when all passed, unless you gave `ALLES_LOGS` (or `LOGS`, for one file of `tests/samen/`). What a test
  writes goes in a `Proefmap` (`slarp/werkbank/proefmap.slarp`), and stays only when it failed: beside its log, or where `tools/slarp test FILE` says.

None of them can hear. What can be counted about music is counted (`slarp/kapel/dirigent_test.slarp`): the same notes twice from the same seed and on two
computers, a flood that lands on its bar, every track that there is. How a track sounds is judged in the music room.

The scenarios of the skill `.claude/skills/verify-torengolf/` play the real game with the keys and the mouse of a robot, and check and photograph what comes
of it: `alles.slarp` there plays all of them, in about half a minute, and `alles.slarp boek bouwwiel` only those. They show no window, but they need a video
card. A scenario is a file for the robot; the steps are at the top of `slarp/spel/robot.slarp`. They are no part of `tests/alles.slarp`.

They are that fast because nobody looks (`--zuinig`), and they stay so as long as the game keeps to this:

- **A frame that nobody sees does no work for the eye.** `Spel.goes-by!` only lets the smoke and the sparks go on. The stage is told to the lantern
  (`Toneel.sync!`), and a sheet is laid out (`Vel.end!`), when a picture comes or when a hand is at the sheet. So no rule may read where
  something stands on the screen, unless the pointer is free.
- **A picture is made of one moment.** `Spel.settle!` lets go of what the lantern remembers of older pictures and draws that moment 16 times over each other, for the light.
- **Nothing in a run looks at the clock of the wall**, and every chance comes from the seed, the face of the player too. Two runs give the same states.
- **The start of a match counts 65 times.** Work that is done for each texel or each plant reads the document once, and not every time
  (`slarp/toneel/veen.slarp`, `groei.slarp`).

To see a change with your own eyes, play it by a script (`--robot=FILE`), or photograph it: `tools/toon_sfeer.slarp` for the levels,
`tools/toon_model.slarp` for a model, and `slarp/spel/proefblad.slarp` for a screen.

## Not there yet

- Playing through Steam was tested with a stand-in for Steam (`tests/nepsteam.slarp`), not yet between two accounts.
- An invite works while the game is open. Starting the game from an invite (`+connect_lobby`) needs an app id of our own; with 480 Steam starts Spacewar.
- Inviting has a key (`I`) but no controller button, and a player cannot choose their own keys.
- No host migration: when the host leaves, the session ends.
- The game was never started on a Mac.
- The balance of the towers was set by matches without players, in Stroe and Wiron on the two easiest difficulties: how much of what came the towers stopped alone, with
  enough food, and with only mills or only storks to bring it. Teams, the hardest difficulty and long rows of mills were not measured.
- The lantern that the koster of Stroe holds gives no light: `modellichten` knows models, not the parts of a doll.
- The sounds are synthesised.
- The voices of the orchestra were set by measuring (pitch, loudness, how far the vowels differ), not by ear. English words are read by the Dutch rules.
- The tracks and sounds were written and measured (levels, timing, which parts play when), hardly listened to. The music room is the place to judge them.
- Nothing records a track or a voice to a file any more, to measure it again.
- A wave lands on its bar when the ebb is ten bars or longer. In a shorter ebb the tempo cannot bend enough and the wave comes up to a third of a bar off.
- The figures' movements were judged from pictures, not from playing.
- The look was tuned from pictures on one or two graphics cards.
- One campaign. The other places on the map, Eirland and the Glazen Berg among them, are ideas in [rough-ideas.md](rough-ideas.md).
