# Torengolf verification map

This folder is the maintained list of what a player can do in Torengolf and
how to prove each thing with `drive.slarp`. Read this index before driving, then
use the matching feature file as the recipe.

## Baseline preconditions

- `.claude/skills/verify-torengolf/doctor.slarp` prints no `FAIL`.
- Every run is started by `drive.slarp` in solo mode, without a window. Never drive the game that
  the user has open.
- `drive.slarp` starts in `oefenspel` (`wereld/oefen/oefenspel.slarp` of this skill), with the
  campaign's way back switched off. The game itself starts in `korpshuis`, the hub of the campaign.
  The test range needs `--ruleset=proefbaan`.
- An oefenspel run starts at wave 1 in phase `wacht`, 150 coins, 2 points, 1 guild point, 20 lives, no class, the book
  open on the growth web in choose mode and the mouse free.

## Driving conventions

- Start every scenario with `wait 3`.
- In oefenspel, pick a class (`tap 1`) before anything else. That catches the mouse; without
  it the game ignores G, the build wheel (Q), strikes and blasts.
- On the test range the mouse is caught from the start: the first `click left` is a strike.
- Move with `walkto X Z` over known waypoints, not with timed `hold W`, so a scenario survives
  movement tuning.
- Use only steps that a hand can do. The robot has a few that change the game itself (`coins`, `tower`,
  `move`); they prove nothing here.

## Proof and skip reporting

- Take `state` and `shot` before the action and after it, and put the result in `expect` lines.
- Name the evidence folder, the verdict line and the screenshots you opened.
- A feature reached through one entry point is not proven for its other entry points. Say which
  one you drove.
- If a precondition is missing (a tower locked, too few coins), report the failure and its
  reason. Do not change the journey to get a pass.

## Feature entry contract

Each feature file starts with an H1 title and one paragraph that says what the player sees. It
then has exactly four H2 sections, in this order:

1. `Sub-features`: short IDs, one line each.
2. `How to get to it (user POV)`: every way a player gets there.
3. `Driving it with drive.slarp`: begins with `Preconditions:`, then labelled steps that pair the
   player action with the scenario lines and what to observe.
4. `Gotchas`: traps that waste a run or make it prove nothing.

## Features

- [Choose a class](./ambacht-kiezen.md): take a class's start in the web, at the start and with C between waves. Proven: `scenarios/ambacht_kiezen.txt`, `scenarios/ambacht_wisselen.txt`.
- [Choose what to build: the build wheel](./bouwwiel.md): hold Q, steer, let go, with a text block that says what letting go does; number keys while it is open; a tap of Q puts away; the hand panel shows what is in hand. Proven: `scenarios/bouwwiel.txt`, `scenarios/bouwwiel_zes.txt` (a group of ten, with three stand-ins).
- [Build and sell a tower](./toren-bouwen.md): the group Torens on the build wheel (1 is the arrow tower), place with left mouse, sell with X. Proven: `scenarios/toren_bouwen.txt`.
- [Storks that bring the balls](./ooievaarsnest.md): the nest in the group Aanvoer, its ring, birds that fetch from veins and feed the emptiest tower. Proven: `scenarios/ooievaarsnest.txt`.
- [Build decks and other pieces](./bouwsels.md): the groups Basis, Glijbanen and Navigatie, edge, stack and grid, the glijbaan drop, bend and run-up, fine turning on open ground, X removes. Proven: `scenarios/vlonders_bouwen.txt`, `scenarios/trap_en_ladder.txt`, `scenarios/surflijn_bouwen.txt`, `scenarios/toren_aan_vlonder.txt`, `scenarios/brug_over_weg.txt` (a bridge over the road), `scenarios/torentop.txt` (a ladder up a tower, decks to the next one, a tower on a deck); with a controller `scenarios/pad_bouwen.txt`.
- [Start a wave](./golven.md): G begins the first wave and calls the next one early; the rest in between, with its clock. Proven: `scenarios/golf_starten.txt`, `scenarios/duinen_rust.txt`.
- [Strike, change stroke, blast](./slag-en-knal.md): the ball that falls, wind-up strike, the wait for a new ball, a row of balls, the three strokes, keys 1 to 3, R and the mouse wheel, blast-jump. Proven: `scenarios/slag_en_knal.txt`, `slag_valt.txt`, `slag_helling.txt`, `slag_herstel.txt`, `slag_rij.txt`, `slag_drijven.txt`, `slag_rollen.txt`, `slag_afkoelen.txt`, `slag_boog.txt`, `knal_en_stok.txt` (what comes out of the arm); with a controller `pad_slag.txt` (test range).
- [The mist on the bog](./veennevel.md): a glowing sheet of mist on the bog, none on the square, that parts and closes round a wading kolver. Proven: `scenarios/veennevel.txt` (screenshots).
- [The campaign](./veldtocht.md): the korpshuis, the map table, the chapters, the end tally that leads on, campaigns of the player, and straight into a level from the start menu. Proven: `scenarios/veldtocht_begin.txt`, `scenarios/duinen_agenda.txt`, `scenarios/veldtocht_einde.txt`, `scenarios/eigen_tocht.txt`, `scenarios/veld_kiezen.txt`, `scenarios/veld_hosten.txt`; with a controller `scenarios/pad_kaart.txt`.
- [Agents in the game](./agents.md): the switch in the start menu, and what an agent can do there. Proven: `scenarios/agents_schakelaar.txt`; the agent itself only in `slarp/werkbank/agent_test.slarp` and `tests/werkplaats_mcp.slarp`.
- [Something to use](./gebruik.md): F at the map table, the guild table, the hat rack and a guide; the sign, and which of two it is for. Proven: `scenarios/gebruik.txt`.
- [The book](./boek.md): it lies on the guild table where a level has one, else Tab opens it anywhere: the growth web and the guild tree, where points are spent. Proven: `scenarios/gildetafel.txt`, `scenarios/boek.txt`, `scenarios/gilde_verbond.txt`.
- [Controls](./besturing.md): the page "Besturing", in the start menu and with F1 in a match: rebind keys, mouse buttons and controller buttons, sensitivity, Y axis. Proven: `scenarios/besturing_menu.txt`, `scenarios/besturing_in_het_spel.txt`.
- [The menu of a match](./pauze.md): Esc and Start; the match stands still for who plays alone; it comes by itself when the player turns away or the controller goes. Proven: `scenarios/pauze.txt`.
- [The camera at a wall](./camera.md): what of the kolver is in the way thins out. Proven: `scenarios/camera_muur.txt` (screenshots).
- [The hat rack](./kapstok.md): K opens it anywhere: take a free hat by number, click or Enter, another face, the kolver faces the player meanwhile. Proven: `scenarios/hoed_kiezen.txt`.
- [The doll that takes shape](./pop.md): a kolver's doll starts in the plain outfit of its class and gains colour, build and dress with the nodes its player takes on the web; the hat rack shows it from the front. Proven: `scenarios/pop_groeit.txt`, `scenarios/pop_gekleed.txt` (a player who begins with fourteen points).
- [The mind that leaves at the top of a lob](./uittreding.md): Uittreding on the web, the view from above, the bolts, the way home, the rest. Proven: `scenarios/uittreding.txt`.
- [The plane on a sling](./vlieger.md): build it, launch it with a struck ball of turf, fly, fire hail, crash. Proven: `scenarios/vlieger.txt`.
- [A talk with a guide](./gidsen.md): F beside somebody of the place: the view goes to a frame and becomes a painting, they speak, one asks, they answer. Proven: `scenarios/gids_praten.txt` (keys and controller); two players only in `tests/samen/gidsen.slarp`.
- [Friendly fire](./stoot.md): impacts and towers push a kolver. Proven: `scenarios/stoot.txt`; a friend's ball only in `tests/samen/stoot.slarp`.
