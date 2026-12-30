---
name: verify-torengolf
description: Drive the real Torengolf game (Godot 4.8) the way a player does, with real key and mouse events in a virtual display, and capture proof (screenshots, state snapshots, a step log). Use to prove a gameplay, HUD, tower, wave, class, stroke or movement change works in the running game, not just in the module tests; to reproduce a bug a player would see; or when asked to "run", "play" or "screenshot" the game.
---

# Verify Torengolf

Torengolf is a co-op golf and tower-defence game in Godot 4.8. A player touches
it through a 3D window: WASD, mouse look, left mouse to strike or build, Q for
the build wheel to choose what to build, G, X, Tab, C. This skill starts the game solo on a virtual screen
(`tools/met_scherm.slarp`: Xvfb, and on a Mac a window that never comes on the screen) and plays a **scenario** through `Input.parse_input_event`, the
same input path a keyboard and mouse take. Every action and its result go into
an evidence folder.

Everything lives in `.claude/skills/verify-torengolf/`:

| File | What it is |
| --- | --- |
| `doctor.slarp` | Read-only readiness check. Run it first and whenever something looks off. |
| `drive.slarp SCENARIO [GAME_ARG ...]` | Launches one isolated run, plays the scenario, writes evidence, exits with the verdict. |
| `alles.slarp [SCENARIO ...]` | Drives every scenario (or the ones named) side by side, `VERIFY_JOBS` at a time (default: as many as fit in the free video memory, six at most), and prints PASS or FAIL per scenario. A minute and a quarter for all of them. |
| `cleanup.slarp` | Stops runs that drive.slarp started (and only those). Keeps evidence. |
| `drive_module.gd` | The driver, added to the match with `--with`. Its header lists every scenario step. |
| `scenarios/*.txt` | Proven scenarios. Copy one to start a new one. |
| `features/` | The feature map: what to verify and how. Read `features/README.md` before driving. |

Paths below are from the repo root, `/home/tim/torengolf`.

## Doctor

```sh
.claude/skills/verify-torengolf/doctor.slarp
```

Every line must say `ok` (a `warn` about import is fine; drive.slarp imports).
It checks: the Godot binary exists and is 4.8 (default: `godot` on PATH,
override with `GODOT=`), what the virtual screen needs exists (`Xvfb`, or on
a Mac `clang`), the
project has been imported (`.godot/global_script_class_cache.cfg`), which
commit and how many changed files you are on, and that no earlier run is
still alive. Exit 0 means drive.

## Launch

There is no long-lived instance. Each `drive.slarp` call is one launch, one
scenario and one teardown. A run plays at a fixed 60 frames per second with
a fixed seed, on the game's own clock, so it plays the same way every time,
however busy the machine is: runs may go side by side, and one passing run
is proof. Nobody looks at the window but the shots, so only those are drawn,
and in between the game takes just the time it needs to compute: a scenario of
a minute is over in five to ten seconds. The game does not notice: with
`--drive-tekent=alles` every frame is drawn, the log is the same and the
pictures differ no more than their grain. `VERIFY_REALTIME=1` plays
on the wall clock instead, as on a player's machine, and then waits until it
runs alone; use it for what depends on the real frame rate.

```sh
.claude/skills/verify-torengolf/drive.slarp toren_bouwen                       # oefenspel (drive.slarp's default; the game starts in korpshuis)
.claude/skills/verify-torengolf/drive.slarp slag_en_knal                       # the test bench, from its "# args:" line
.claude/skills/verify-torengolf/drive.slarp my_check --level=proefbaan         # any game argument passes through
```

A scenario can carry its own game arguments on lines that start with
`# args: ` (for example `# args: --ruleset=res://tests/toetsbank.tscn`, or a stand-in module
with `--with=`); drive.slarp puts them before the ones on its command line, so
every scenario in `scenarios/` runs with its name alone.

What it runs (also saved as `command` in the evidence folder):

```
tools/met_scherm.slarp 1600x900 $GODOT --fixed-fps 60 --audio-driver Dummy --path . --resolution 1600x900 -- \
  --solo --seed=1 --drive-tekent=foto --with=drive:res://.claude/skills/verify-torengolf/drive_module.gd \
  --drive=<scenario> --drive-out=<evidence dir> --quit-after=120 [GAME_ARG ...]
```

- `--solo` is an offline host: no port, no network, nothing shared, so any
  number of runs can go side by side.
- On a fresh clone it first runs `$GODOT --headless --import` (needed so
  Godot knows the classes); that takes a minute.
- **Ready** is the line `[drive] ready` in `godot.log`: the match has started
  and every module is set up. The first scenario step should still be
  `wait 3`: the level, the HUD and (in oefenspel) the book in choose mode need a
  moment to appear.
- When the driver or another module does not load (a parse error, a missing
  file) the run ends at once with exit 3. Look for `SCRIPT ERROR` in
  `godot.log`.
- `VERIFY_TIMEOUT=SECONDS` changes the limit in game time (default 120).
  Reaching it exits 2 with no verdict. `VERIFY_LIMIT` (default 600) is the
  limit on the wall clock; reaching that exits 142.
- `VERIFY_SIZE=1280x720` changes the size of the window and the virtual
  screen (default 1600x900).
- Do not use `--headless`: the gameplay modules ignore input without a
  window, and the driver refuses to run.

Exit codes: `0` every `expect` held, `1` an `expect` failed (the line
`[drive] FAIL ...` names each one), `2` timed out, `3` a module did not load, anything else is a crash.

Teardown is automatic: the scenario's `quit` step ends Godot, and the virtual screen
goes with it. drive.slarp notes the process of each run (`pid` in the
evidence folder while it runs) so `cleanup.slarp` can stop a stuck one.

## Drive

A scenario is a text file, one step per line, `#` starts a comment. The full
list is in the header of `drive_module.gd`. The ones you need most:

| Step | User action |
| --- | --- |
| `wait 2` | Let the game run 2 s. |
| `tap G` / `tap 1` / `tap X` / `tap TAB` / `tap ESC` | Press and release a key (by physical key: letters, digits, SPACE, TAB, ESC, ENTER, CTRL, SHIFT, F3). |
| `hold W 1.5` / `down SHIFT` / `up SHIFT` | Hold keys. |
| `click left` / `click right` | Mouse click where the pointer is: the window centre (the crosshair) until a `point` step moves it. |
| `point web ID` / `point gilde ID` / `point control NAME` / `point X Y` | Move the pointer over a node of the book's growth web or of its guild tree, to the middle of the visible control with that node name, or to a window pixel. |
| `mouse left down` / `wait 0.8` / `mouse left up` | Wind up and strike. |
| `wheel up` | Change stroke with the mouse wheel (or turn a ghost; the build wheel is `down Q`, `look`, `up Q`). |
| `look DX DY` | Move the mouse. 0.0025 rad per pixel: 1257 px is half a turn, +DY looks down. |
| `face X Z` | One mouse motion that turns toward world point X, Z. |
| `aim X Y Z` | One mouse motion that puts the crosshair on world point X, Y, Z. |
| `aim mob` | The same, on the spirit nearest to the kolver. |
| `walkto X Z` | Hold W, steer with the mouse and stop there: at rest, as a rule within 0.3 m, at any frame rate. Fails the run when it is not within 0.8 m by the time limit; give waypoints around walls, posts and water. It may end looking back at the spot: `face` next. |
| `until KEY OP VALUE [SECONDS]` | Wait until a snapshot key holds, as in `expect` (default 20 s); fails the run if it never does. `until kolver_ground == ramp 5`. |
| `surf A` / `surf D` | Ride a glijbaan's face to its end with the strafe keys and the mouse. The letter is the key toward the ridge. Step onto the face first and let go of W. |
| `shot NAME` | Save `NAME.png` of the window. |
| `state NAME` | Save `NAME.json`: book_open, book_choosing, rack_open, hat, face (the hat rack: the id of the hat worn and the number of the face), doll_taken, doll_parts (the doll: how many nodes it shows, the parts in sight, comma-separated), phase, wave, lives, coins, towers, tower_selected, structures, structure_selected, structure_top_y, structure_spots, world_joins, aim_hit, build_group, wheel_open, wheel_group, wheel_hover (the build wheel), class, mobs, balls, pins_standing, stroke, stroke_charge, strokes (swung since the start), blast_charges, kolver_x/y/z, kolver_speed, kolver_ground (floor, ramp or air), view_yaw, view_pitch, mouse_captured. |
| `expect NAME KEY OP VALUE` | Check a snapshot key. `""` is empty; `start.coins` compares with another snapshot. |
| `quit` | End the run with the verdict. |

Rules for the user path:

- **Oefenspel opens the book in choose mode** (the growth web, where a class
  is chosen by taking its start) and the mouse free. `tap 1` (or `tap 2`,
  `tap 3`) takes a start, closes the book and captures the mouse. Until the
  mouse is captured, G, the build wheel, strikes and blasts are ignored.
- **Choosing what to build** goes through the build wheel: `down Q`, `look DX DY` to the group
  (`0 -150` Torens, `150 0` Basis, `0 150` Glijbanen, `-150 0` Navigatie), `tap N` for its Nth
  kind, `up Q`; or steer on to a card and let go. `hold Q 0.05` is a short tap: it puts away what
  is in hand. With the wheel closed a number key builds nothing. See `features/bouwwiel.md`.
- **The book lies on the guild table** in a level that has one (group `gildetafel`): Tab and C open
  it there only. A scenario about the book itself runs on a level without a table
  (`# args: --level=res://tests/oefenbaan.tscn`). See `features/boek.md`.
- **The test bench (`tests/toetsbank.tscn`) has no classes**: the first `click left` only captures the
  mouse; strike after that.
- The only places the driver reads game state are `state` and the aim math
  in `face`/`walkto`. It never calls `request_*` or other setters. Do not add
  any: a scenario that changes the game through a service skips the user path
  and proves nothing.
- Known coordinates in `tests/oefenmarkt.tscn`: the kolver starts at about
  (33, 6.2) on the market square, looking west and a little south, the guild table at (31, 18) in view
  (its book opens within 2.6 m: (31.2, 15.8)). No tower may be built within 10.5 m of
  (38, 11); decks may. Outside the square the ground is a bog (about
  0.56 m/s, no jump): build out with decks from the yellow rings at the
  square's west edge, such as (30.5, 5), over the brook (x 25 to 31). The
  road runs (36, 10) west over a dam at (27, 10), then (20, 10) → (12, 2) →
  north along x = 12, and refuses towers, and pieces lower than 3 m above it.
- A run is 15 to 30 s of game time. Change one thing at a time and re-run;
  a scenario that walks somewhere takes a few attempts to get right. Look at
  the screenshots: the HUD's red toasts say why something was refused
  (`Daar staat iets in de weg`, `Er staat iemand in de weg`, `Te steil`).

## Evidence

Each run writes to `.verify/<scenario>-<YYYYmmdd-HHMMSS>/` in the repo.
`.verify/` is listed in `.git/info/exclude` and Godot skips dot folders, so it
never shows in git or in the editor.

| File | Content |
| --- | --- |
| `log.txt` | Every step with game time, every snapshot as JSON, every `expect` as `ok` or `FAIL`, the verdict. |
| `*.png` | Screenshots from `shot`. |
| `*.json` | Snapshots from `state`. |
| `godot.log` | Full engine output. The `ERROR: ... leaked at exit` lines at the end are normal for this project. |
| `command`, `revision`, `exit_code` | Exactly what ran, on which commit with which changed files, and how it ended. |

Proof standards:

- Drive the real user path: keys and mouse as the player uses them. The
  module tests in `tests/*_module.gd` call services directly; they are good
  tests but not proof that a player can do it.
- Capture the action and the result: a `state` and a `shot` before the
  action, and again after. One final screenshot is not proof.
- Check the side effects, not only the picture: coins spent, a tower counted,
  a wave phase changed, the kolver's height. Use `expect` so the verdict is in
  the log.
- When reporting, give the evidence folder, the verdict line, and the
  screenshots that show the change. Open the PNGs yourself before claiming
  what they show.
- Multiplayer (host plus clients) is not driven by this skill. For that, the
  repo's own `tests/spel_net.slarp` and `tests/*_net.slarp` run bots across
  real network sessions (`GODOT=<binary> tests/spel_net.slarp`); say they
  are bot runs, not player runs.

## Cleanup

```sh
.claude/skills/verify-torengolf/cleanup.slarp
```

This stops any run whose `pid` file is still in `.verify/` (a run you
interrupted or that hung), with all that it started. It never kills by name,
so the user's own editor or game keeps running. It removes nothing else: the
evidence stays in `.verify/`. To clear old evidence, the user can delete
`.verify/` themselves. Run cleanup after every failed or interrupted
attempt.

## Writing a new scenario

1. Find the feature in `features/` and follow its recipe. If it is not
   there, add a file for it (see `features/README.md`).
2. Copy the closest file in `scenarios/` to `scenarios/<name>.txt`. Start with
   `wait 3`, take a `state` and a `shot` before the action, act, wait for the
   game to react, then `state`, `shot` and `expect`.
3. Run it, open the screenshots, fix, and repeat until `[drive] PASS`.
4. Keep scenarios that prove a lasting feature in `scenarios/`. Put one-off
   checks in your scratch directory and pass their full path to drive.slarp.
