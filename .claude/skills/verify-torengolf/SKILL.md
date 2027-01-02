---
name: verify-torengolf
description: Drive the real game Colvekerels (torengolf) the way a player does, with real key and mouse events and without a window on the screen, and capture proof (screenshots, state snapshots, a step log). Use to prove a gameplay, HUD, tower, wave, class, stroke or movement change works in the running game, not just in the tests of the parts; to reproduce a bug a player would see; or when asked to "run", "play" or "screenshot" the game.
---

# Verify Torengolf

Colvekerels, in this repo also called torengolf, is a co-op golf and tower-defence game: one native program, `build/dev/colvekerels`,
written in Slarp. A player touches it through a 3D window: WASD, mouse look, left mouse to strike or build, Q for the build wheel to
choose what to build, G, X, Tab, C. This skill starts the game solo and hidden (no window on anybody's screen, no sound, no Steam, none of
the user's saves) and plays a **scenario**: a file for the robot of the game. Its keys and mouse go through the row of events of SDL, the
same input path a keyboard and mouse take. Every action and its result go into an evidence folder.

Everything lives in `.claude/skills/verify-torengolf/`:

| File | What it is |
| --- | --- |
| `doctor.slarp` | Is this computer ready? Run it first and whenever something looks off. |
| `drive.slarp SCENARIO [GAME_ARG ...]` | Launches one isolated run, plays the scenario, writes evidence, exits with the verdict. |
| `alles.slarp [SCENARIO ...]` | Drives every scenario (or the ones named) side by side, and prints PASS or FAIL per scenario. All of them take about half a minute. |
| `cleanup.slarp` | Stops runs that drive.slarp started (and only those). Keeps evidence. |
| `scenarios/*.txt` | Proven scenarios. Copy one to start a new one. |
| `wereld/oefen/` | The practice levels: `oefenspel`, a market town with waves and a bog, and `oefenbaan`, a small level without a guild table. |
| `features/` | The feature map: what to verify and how. Read `features/README.md` before driving. |

The steps of a scenario are listed at the top of `slarp/spel/robot.slarp`, the keys of a snapshot at the top of
`slarp/spel/toestand.slarp`, the arguments of the game at the top of `slarp/spel/spel.slarp`, and what the rules of the game are in
`docs/regels.md`. Paths below are from the root of the repo.

## Runs are fast: use them that way

The game plays a scenario without drawing it, as fast as the computer can. Only a `shot` is drawn, in full.

| What | Costs about |
| --- | --- |
| Starting the game | 1.5 s |
| A minute of the game | 1 to 2 s |
| A `shot` | 0.1 s |
| One scenario, with everything | 2 to 6 s |
| `alles.slarp`, all 65 | half a minute |

So:

- **Run it in the foreground and wait.** No background job, no `sleep`, no loop that looks in a log: that takes longer than the run.
- **Several scenarios go in one command**: `alles.slarp boek bouwwiel gilde_verbond`, not one `drive.slarp` after the other. It finds out by
  itself how many fit side by side, so leave `VERIFY_JOBS` alone.
- **While you work, play the scenarios of what you change; play all of them before you say that it is done.** Half a minute is no reason to skip it.
- **Leave `VERIFY_REALTIME=1` out.** It plays by the clock and draws every picture: a run of two minutes takes two minutes. It is only for the
  frame rate itself and for what shows between two pictures. Verdicts, states and shots do not get better from it.
- **Do not start the game by hand with `--robot=`.** `drive.slarp` knows the arguments that make it fast (`--vast --zuinig`) and safe.
- **A long `wait` is cheap, a guessed one is not.** `until mobs > 0 40` goes on as soon as it holds, and says what did not hold.
- A rule that needs no hands and no picture is a test beside its part (`slarp/partij/*_test.slarp`, `docs/maken.md`): that takes less than a second.

`alles.slarp` names the three slowest scenarios, with what they cost, and says so when a run takes more than a second for each scenario. Then
something in the game got slow for everybody, and that is worth a look.

## Doctor

```sh
.claude/skills/verify-torengolf/doctor.slarp
```

It must print no `FAIL`. It builds the game when `slarp/` changed, looks whether the libraries lie beside it, plays half a second of it
hidden to see whether there comes a picture (that takes a video card with Vulkan, or Metal on a Mac), and says which commit and how many
changed files you are on, and which runs still go. Exit 0 means drive.

## Launch

There is no long-lived instance. Each `drive.slarp` call is one launch, one scenario and one teardown. A run goes by ticks, 60 a second of
the game's own clock, with the same chances every time, so it plays the same way however busy the computer is: runs may go side by side,
and one passing run is proof. Nobody looks at the picture but the shots, so in between nothing is drawn: the window stays empty, and what a
player would see is worked out only for a shot. `VERIFY_REALTIME=1` plays by the wall clock and draws everything, as a player has it; use it
only for what depends on the real frame rate, with nothing beside it.

```sh
.claude/skills/verify-torengolf/drive.slarp toren_bouwen                       # oefenspel (drive.slarp's default; the game starts in korpshuis)
.claude/skills/verify-torengolf/drive.slarp slag_en_knal                       # the test range, from its "# args:" line
.claude/skills/verify-torengolf/drive.slarp my_check --ruleset=proefbaan       # any argument of the game passes through
```

It builds the game first when a source changed. What it runs is saved as `command` in the evidence folder:

```
build/dev/colvekerels --solo --verborgen --zonder-geluid --steam=uit --veldtocht-terug=0 --veldtocht-bestand=geen --parcours-bestand=geen \
  --wereld=<evidence dir>/wereld --map=<evidence dir>/map --robot=<scenario> --bewijs=<evidence dir> --breed=1600 --hoog=900 \
  --quit-after=300 --vast --zuinig --ruleset=oefenspel [GAME_ARG ...]
```

A scenario can say in its comments what match it needs, so every scenario in `scenarios/` runs with its name alone:

- `# args: --ruleset=proefbaan` gives arguments to the game. They come before the ones on the command line.
- `# menu` begins in the start menu instead of in a match. See `besturing_menu`.
- `# in waarden/torens: (toren "proef1" ...)` changes a document of the game for this run only: the group takes the place of the one that
  begins with the same word and name, or comes at the end of the document. The run plays a copy of `wereld/`, with the practice levels as
  `oefen/`, so nothing in the project changes. See `bouwwiel_zes`, `pop_gekleed`, `veldtocht_einde`.
- `# menu` begins in the start menu instead of in a match: `point menu velden` and `point veld NAME` go on from there. See `veld_kiezen`.
- `# own veldtochten/proef/weitje: (level weitje ...)` puts a document in the own folder of the player. It counts when the run plays the
  `wereld/` of the project itself, so add `--wereld=` to the `# args:` line. See `eigen_tocht`.

Settings: `VERIFY_SIZE=1280x720` is the size of the picture (default 1600x900); `VERIFY_LIMIT` is how many seconds of the wall clock a run
may take (default 300).

Exit codes: `0` every `expect` held, `1` something did not (each line `FAIL ...` names one), `2` not over within the limit, `3` the game
does not build, `4` the video card had no room (that says nothing about the game; `alles.slarp` plays such a run again by itself), anything else
is a crash.

## Drive

A scenario is a text file, one step per line, `#` starts a comment. A step begins when the one before it is over. The ones you need most:

| Step | User action |
| --- | --- |
| `wait 2` | Let the game run 2 s. |
| `tap G` / `tap 1` / `tap TAB` / `tap ESC` | Press and release a key: letters, digits, SPACE, TAB, ESC, ENTER, CTRL, SHIFT, the arrows, F1 to F12, and mouse1 to mouse5 for the mouse buttons. |
| `hold W 1.5` / `down SHIFT` / `up SHIFT` | Hold keys. |
| `click left` / `click right` | A click where the pointer is. |
| `point web ID` / `point gilde ID` / `point hoed NAME` / `point gezicht` / `point vertrek` / `point einde NAME` / `point pauze NAME` / `point X Y` | Move the pointer to a node of the growth web or of the guild tree in the open book, a hat or the other face on the hat rack, the button of the map, a button of the end tally (`opnieuw`, `verder`, `huis`, `blijven`), one of the menu of the match (`verder`, `besturing`, `beeld`, `geluid`, `kapstok`, `huis`, `startmenu`, `sluiten`), or a place in the window. `point toets ACTION N` (a slot), `point besturing NAME` (a button) and `point menu NAME` are for the controls page. |
| `mouse left down` / `wait 0.8` / `mouse left up` | Wind up and strike. |
| `wheel up` | Change stroke with the mouse wheel (or turn a ghost; the build wheel is `down Q`, `look`, `up Q`). |
| `look DX DY` | Move the mouse. 0.0025 rad per unit: 1257 is half a turn, +DY looks down. |
| `pad lb` / `stick left 0 -1` | A button or a stick of a controller. |
| `unplug` / `plug` | The controller loses its connection, and comes back. |
| `away` | Another window comes in front. |
| `face X Z` | One mouse motion that turns toward world point X, Z. |
| `aim X Y Z` / `aim mob` | One mouse motion that puts the crosshair on that point, or on the nearest spirit. |
| `walkto X Z` | Hold W, steer with the mouse and stop there: at rest, as a rule within 0.3 m. Fails the run when it is not within 0.8 m by the time limit; give waypoints around walls, posts and water. It may end looking back at the spot: `face` next. |
| `until KEY OP VALUE [SECONDS]` | Wait until a snapshot key holds, as in `expect` (default 20 s); fails the run if it never does. `until kolver_ground == ramp 5`. |
| `surf A` / `surf D` | Ride a glijbaan's face to its end with the strafe keys and the mouse. The letter is the key toward the ridge. Step onto the face first and let go of W. |
| `shot NAME` | Save `NAME.png` of the screen. |
| `state NAME` | Save `NAME.json`: what the game knows (`slarp/spel/toestand.slarp` lists the keys). |
| `expect NAME KEY OP VALUE` | Check a snapshot key: `==`, `!=`, `<`, `>`, `<=`, `>=`, or `has` for a part of a text. `""` is empty; `start.coins` compares with another snapshot. |
| `quit` | End the run with the verdict. |

Rules for the user path:

- **Oefenspel opens the book in choose mode** (the growth web, where a class is chosen by taking its start) and the mouse is free. `tap 1`
  (or `tap 2`, `tap 3`) takes a start, closes the book and catches the mouse. Until then G, the build wheel, strikes and blasts do nothing.
- **Choosing what to build** goes through the build wheel: `down Q`, `look DX DY` to the group (`0 -150` Torens, `190 -62` Aanvoer,
  `88 121` Basis, `-88 121` Glijbanen, `-143 -46` Navigatie), `tap N` for its Nth kind, `up Q`; or steer on to a card and let go.
  `hold Q 0.05` is a short tap: it puts away what is in hand. With the wheel closed a number key builds nothing. See `features/bouwwiel.md`.
- **The book lies on the guild table** in a level that has one: F, Tab and C open it there only. A scenario about the book itself runs on a
  level without a table (`# args: --ruleset=oefenbaan`). See `features/boek.md`.
- **The test range (`--ruleset=proefbaan`) has no classes to choose**: the mouse is caught from the start, so the first `click left` is a
  strike already.
- The robot also knows steps that no hand can do (`ball`, `move`, `tower`, `coins`, `hurt`, `go`). They are for pictures and tests. Do not
  use them in a scenario here: one that changes the game past the hands skips the user path and proves nothing.
- Known coordinates in oefenspel: the kolver starts at about (33, 6.2) on the market square, looking west and a little south, the guild
  table at (31, 18) in view (its book opens within 2.6 m: (31.2, 15.8)). No tower may be built within 10.5 m of (38, 11); decks may.
  Outside the square the ground is a bog (about 0.56 m/s, no jump): build out with decks from the yellow rings at the square's west edge,
  such as (30.5, 5), over the brook (x 25 to 31). The road runs (36, 10) west over a dam at (27, 10), then (20, 10) → (12, 2) → north along
  x = 12, and refuses towers, and pieces lower than 3 m above it.
- A run is 15 to 60 s of game time. Change one thing at a time and re-run; a scenario that walks somewhere takes a few attempts to get
  right. Look at the screenshots: the red toasts say why something was refused (`Daar staat iets in de weg`, `Er staat iemand in de weg`,
  `Te steil`).

## Evidence

Each run writes to `.verify/<scenario>-<YYYYmmdd-HHMMSS>/` in the repo. `.verify/` is listed in `.git/info/exclude`, so it never shows in git.

| File | Content |
| --- | --- |
| `log.txt` | Every step with its time, every snapshot as JSON, every `expect` as `ok` or `FAIL`, the verdict, and what the game complained of. |
| `*.png` | Screenshots from `shot`. |
| `*.json` | Snapshots from `state`. |
| `wereld/`, `map/` | The documents that this run played, and the empty folder that it had for its saves. |
| `command`, `revision`, `exit_code` | Exactly what ran, on which commit with which changed files, and how it ended. |

Proof standards:

- Drive the real user path: keys and mouse as the player uses them. The tests beside the parts (`slarp/partij/*_test.slarp`) ask the game
  directly; they are good tests but not proof that a player can do it.
- Capture the action and the result: a `state` and a `shot` before the action, and again after. One final screenshot is not proof.
- Check the side effects, not only the picture: coins spent, a tower counted, a wave phase changed, the kolver's height. Use `expect` so
  the verdict is in the log.
- When reporting, give the evidence folder, the verdict line, and the screenshots that show the change. Open the PNGs yourself before
  claiming what they show.
- Multiplayer (host plus guests) is not driven by this skill. `tests/alles.slarp samen/` plays a host and its guests in one program; say
  that those are no player runs.

## Cleanup

```sh
.claude/skills/verify-torengolf/cleanup.slarp
```

This stops any run that still goes (one you interrupted or that hung): it reads the `pid` file in `.verify/`, and stops that process only
when it is the game writing in that folder. So the game that the user plays keeps running. It takes no names and removes no folders: the
evidence stays, and the user can delete `.verify/` themselves. Run it after every interrupted attempt.

## Writing a new scenario

1. Find the feature in `features/` and follow its recipe. If it is not there, add a file for it (see `features/README.md`).
2. Copy the closest file in `scenarios/` to `scenarios/<name>.txt`. Start with `wait 3`, take a `state` and a `shot` before the action,
   act, wait for the game to react, then `state`, `shot` and `expect`.
3. Run it, open the screenshots, fix, and repeat until `PASS`.
4. Keep scenarios that prove a lasting feature in `scenarios/`. Put one-off checks in your scratch directory and pass their full path to
   drive.slarp.
