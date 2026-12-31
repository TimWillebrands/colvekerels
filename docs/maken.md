# Making Colvekerels

For who wants to change the game or add to it. Most changes need no code: see
[Where to change what](#where-to-change-what). Read
[The seam](#the-seam) before you write a module, [kern.md](kern.md) before you
write or change a rule of the game,
[design.md](design.md) before you change anything a player sees,
[spelontwerp.md](spelontwerp.md) for the rules of the game and
[wereld.md](wereld.md) for its story. [Not there yet](#not-there-yet) lists
what is missing.

## Run from source

You need Godot 4.8, without export templates. The repository includes
barelymusician and the part of the game that is written in Slarp, as built
libraries; they load automatically. After a fresh clone, run
`tools/haal_steam.slarp` once: it fetches Valve's Steam library, which is not in the
repository. Without it the game runs, but Godot logs an error and the Steam
button is not there. Then open the project in the editor once, or run
`godot --headless --import`, so Godot knows its classes.

| In the editor | What it does |
| --- | --- |
| F5 | The menu: play alone, with friends on Steam, open a session (host) or join one by address or code. Arrow keys or `Tab` and `Enter` choose, `Esc` quits. |
| F5, then `Muziekkamer` | The music room: the music of a match with no match around it. See "The music". |
| F5, then `Editor` | The editor of the game itself: levels, prefabs, tracks and rules, with friends and agents. See [The editor](#the-editor). |
| F6 on a ruleset (`rulesets/*.tscn`) | Plays that ruleset offline. |

From a shell:

```sh
godot --path . -- --solo                     # straight into an offline match
godot --path . -- --host                     # open a session on port 24565
godot --path . -- --join=192.168.1.20        # join one (address[:port])
godot --path . -- --solo --ruleset=duinen    # chapter 1: the dunes, an attack
godot --path . -- --solo --ruleset=stroe     # chapter 2: the village in the bog
godot --path . -- --solo --ruleset=wiron     # chapter 3: the town, by night
godot --path . -- --solo --ruleset=proefbaan # the test range: every system, no waves
godot --headless --path . -- --host          # dedicated host, no window
godot --path . -- --solo --ruleset=muziekkamer # straight into the music room
godot --path . -- --solo --ruleset=werkplaats --bestand=veldtochten/wiron/stroe # the editor, with that file open
godot --path . -- --steam=uit                # the menu, without telling Steam
godot --path . -- --solo --muziek=uit        # no music; --muziek=dwaallicht plays that track
```

Without `--ruleset` a session starts in `korpshuis`, the hub. A chapter started
from the command line begins with the points a run would have by then
(`advance_points` in the campaign). `--ruleset` and `--level` count for the
first match only; a journey brings its own.

Rebind keys in Project Settings, Input Map.

**The controller.** `pad_turn_speed`, `pad_tilt_speed`, `pad_curve`,
`pad_dead_zone` and `pad_invert_y` are on the `kolvers` module, `stick_from` of
the build wheel on `bouwmenu`. A module gives its actions a button with
`ensure_pad` and a stick with `ensure_stick` (`core/input_util.gd`), unless the
Input Map has a controller button for that action already. Bind a trigger as the
button `Pad.TRIGGER_LEFT` or `Pad.TRIGGER_RIGHT`: `core/pad.gd` makes one clean
press of its many events. `Pad.word(action, key)` names the control on screen.

## The editor

The game has an editor of its own, which takes the place of Godot's: `Editor` in the menu. Levels,
prefabs, tracks and rules are the text files in `wereld/`; you, your friends and agents change them
at the same time. Play goes into the level that is open, F8 comes back. [werkplaats.md](werkplaats.md)
says how it works and how those files are written.

**A match plays the levels from `wereld/`**, with their rules: a ruleset in `rulesets/` only names the
file. A host sends its own to who joins. Two things are not there yet, and still come from Godot's
files: the tracks (`modules/muziek/stukken/*.tres`; `tools/stukken_naar_wereld.slarp` takes them over, and
only Play in the editor uses those of `wereld/`) and the campaign (`veldtochten/*.tres`). The scenes in
`levels/` are what the levels were made from. Nothing reads them any more: a change there does nothing.

An agent comes in with the server `tools/werkplaats_mcp.slarp`:

```sh
claude mcp add werkplaats -- tools/werkplaats_mcp.slarp
```

## Where to change what

Almost everything is a scene or a property. Code is for behaviour.

| To change | Open | And edit |
| --- | --- | --- |
| The test range: dummies, spirit sources, pieces that stand from the start | `thuis/proefbaan`, in the editor | `Oefenpop` is a spirit that stands still and comes back (kind, health, board). `Geestenbron` sends walkers down its lane while G is on. `Bouwwerk` is a build piece placed in the level. Add them from `bouwdoos/`. |
| The korpshuis: rooms, the climb, the yard, the signs | `thuis/korpshuis`, in the editor | Move and add pieces. `Lesbord` is a sign that teaches one thing (`title`, `text`), `Kiempunt` a point of the race (`order`, `route`), `Korpsklok` the bell that stops the clock, `Kaarttafel` opens the map. The sounds and the map on the table are in `levels/korpshuis/`. |
| The race to the bell | `modules/parcours/parcours.tscn`, the `Kiempunt` markers | Its exported numbers and words. Times are kept in `user://parcours.json`. |
| The test range's purse, points, boards and meter | `rules` of `thuis/proefbaan` | Modules `schatkist`, `aanwas` and `proef`. |
| A campaign: its story, its chapters, their order, the difficulties | `veldtochten/wiron.tres` | `prologue`, `hub`, `in_one_go`, `peilen`, `chapters`; each chapter's `ruleset`, `requires`, `advance_points`, `map_at` and texts. See "A campaign". |
| How long a countdown to a journey runs, the words on the gates | `modules/veldtocht/veldtocht.tscn`, or the node `veldtocht` in a ruleset | `start_seconds`, `leave_seconds`, `return_seconds`, `gate_rest_seconds`, the Words group. |
| The map on the table | `sfeer/kaarten/gouwen.jpg`, `modules/scherm/kaart.tscn` | The picture, and the sheet around it. `map_at` on a chapter and `hub_at` on the campaign place the marks. |
| How a kolver looks | `modules/kolvers/kolver.tscn` | Under `Rig/Lijf`: `Figuur`, the doll (`figuren/pop.tscn`; a class puts its own there), and `Spiegellicht`, the light on its face while the hat rack is open. |
| How a doll takes shape: after how many nodes of the web each part and paint comes, what a node can dress it in, how much dolls differ, their colours, where the hat sits | `modules/kolvers/figuren/pop.tscn` for all, or one class's scene | The root's groups Taking shape (`appears_at`, `painted_at`, `own_shape_at`, `change_seconds`), Dressing (`trimmings`: a name and the parts it puts in sight; `accents`: a name and the limbs it makes thicker or leaner; `accent_range`), Paint (`paints`, `wood`, `colours`), Own shape (the ranges a face picks from) and Hat (`hat_line`). A class's scene sets `coat` and `kit`: the tool it holds from the start. Run `figuren/pop_proef.tscn` (F6) to see what each big node makes of every class (`goals`). |
| The hats: which there are, their order and names | `modules/hoeden/hoeden.tscn`, and a `.tres` per hat beside it | `hoeden`: the list, in the order of the hat rack and of handing out. A hat has `id`, `label`, `model` and `icon`. `file` is where a player's choice is kept. See "The doll and its hat". |
| The hat rack: how near the view comes, its lines | `modules/scherm/kapstok.tscn`, `kapstokvak.tscn` (one card); `modules/scherm/scherm.tscn` | On the rack `view_zoom`, `taken_text`, `face_later_text`; on a card the texts and `focus_scale`; on the module, Hat rack: `rack_text`, `rack_text_seconds`, `no_hats_text`. |
| How a kolver moves, its height, the camera distance | `modules/kolvers/kolver_loop.tres` | Speed, friction, gravity, jump, crouch, sprint, step height. |
| How the bog holds a kolver | `rules` of a level, module `kolvers` | The Bog group: `bog_speed`, `bog_jump`, `bog_landing_keep`. |
| The mist on the bog: on or off, thickness, height, colours, glow, drift, how it reacts to a kolver | The level, its boggy `Veld` (in `veldtochten/wiron/stroe`: `place`, `Grond`, `Veld`) | The Mist group: `mist`, `mist_colour`, `mist_deep_colour`, `mist_thickness`, `mist_height`, `mist_edge`, `mist_clear_near`; Glow: `mist_glow_colour`, `mist_glow`, `mist_glow_wisps` (the wandering lights); Veils: `mist_veil_size`, `mist_veil_speed`, `mist_drift`; Stir: `mist_stir`, `mist_stir_reach`, `mist_stir_settle`. All work live in the editor. |
| How the veils of the mist are drawn, and the clouds they are drawn from | `bouwdoos/veennevel.gdshader`, `bouwdoos/veennevel_ruis.tres` | The shader (`VEILS` is how many lie above each other: fewer is cheaper); the noise's `frequency`, octaves and warp. |
| A ball: mass, bounce, size, look | `modules/ballen/bal_klei.tscn` | The RigidBody3D and its children. |
| A pin | `modules/kegels/kegel.tscn` | The same. |
| The strokes: cooldown, loft, speed, damage, impact, growth, zoom, preview line, how many | `modules/slag/slag.tscn` | The `soorten` list; each kind's groups are Flight, Hitting spirits, Growth with distance flown, Growth with distance rolled (also the speed below which a ball cools, `cools_below`, and how fast, `cooling_rate`) and Aiming. |
| How a rolling ball colours, glows and throws sparks | `modules/ballen/gloed.tscn` | The root's colours and energies, `heat` (0 to 3) to look at a stage in the editor, and the nodes `Licht`, `Halo` and `Vonken`. |
| The blast, the wind-up time, ball limits | `rules` of `thuis/proefbaan`, or of a chapter | The numbers of the module. |
| Which systems are in a match | `rules` of a level | Add, remove or swap modules. |
| The HUD, the wind-up bar | `modules/hud/hud.tscn`, `modules/slag/slag.tscn` | The `Scherm` layer and its controls. |
| The start menu: its words and layout | `core/shell/menu.tscn` | The controls. `{poort}` in the host button’s tooltip becomes the port. On the root, `no_address_text` and the styles of the status note. |
| The paper look of everything a player reads: fonts, colours, buttons, sheets | `sfeer/papier/thema.tres` | The one theme, used by the menu, the screens and the debug lines. Its `Opschrift` styles are for text in the world (`sfeer/papier/opschrift.gd` gives them to a `Label3D`). |
| The pictures of the paper look: parchment, ribbon, bars, icons | `sfeer/papier/beelden/maak_beelden.slarp` | The colours and amounts at the top; run it to draw the pictures again. |
| What only the start menu has: larger letters, wider margins, the focus ring, the address field | `core/shell/menu_thema.tres` | A small theme on the menu's `Kolom` and `Voet`. What it does not name comes from `sfeer/papier/thema.tres` on the menu's root. |
| The note about inviting friends in a Steam game | `core/shell/uitnodiging.tscn` | `open_text`, `code_text`, `note_seconds`, and the place of `Briefje`. |
| Which game Steam takes us for | Project Settings, `steam/initialization/app_data/app_id` | 480 is Valve's test app. |
| The beach behind the start menu | `core/shell/decor.tscn` | Move the kolvers, the fleet and the camera `Kijker`; `starts_as` on a kolver says what it wears. What moves is on the nodes: `Kamp` (how often the crew crouches or looks about), `Vloot` (sailing and swell), `Wolken` (`drift`), `Kijker` (how it sways and follows the mouse) and the particles under `Kamp/Vuur`. It is built when the menu shows and freed when a match starts. |
| The same beach in the game without Godot | `wereld/thuis/decor.slarp` | The same things under the same names: a `figurant` is a kolver at the fire (`look`, `hat`, `face`, `taken`, `shows`), the `kamp`, the `vloot`, the `wolken` and the `uitkijk` have the numbers of what moves, and whatever stands in the `vloot` sails. `slarp/scherm/decor.slarp` shows it. |
| Keys and buttons | Project Settings | Input Map. |

For a match:

| To change | Open | And edit |
| --- | --- | --- |
| The waves of a defence: which spirits, how many, how close, how tough, which road | `rules` of `stroe` and `wiron`, module `golven`; the timeline in the editor | The `waves` list. A wave has groups (kind, count, interval, delay, lane) and an `hp_scale`. `difficulty` makes the whole match harder or easier. |
| An attack: which nests wake when, what they send | `rules` of `duinen`, module `bestorming`; the `Nestplek` markers in the level | `awake_at_start`, `awake_per_nest`, `sortie_seconds`, `tougher_per_minute` and the sorties. |
| The lesson of the first level | `rules` of `duinen`, module `agenda` | `points`: a list of `Agendapunt`: what it says (`story`, `how`, `keys`, `closing`), the bus event that ticks it off (`event`, `with`, `count`), where it points (`place`, an `Agendaplek` in the level) and the `coins` it pays. |
| What towers eat, and where it comes from | `modules/aanvoer/aanvoer.tscn`; an `Ader` in the level; `stof` and `shots_per_ball` on a tower | `far_metres`, `far_worth`, `kanjer_metres`, `kanjer_worth`. `every_seconds` and `ready_max` on the vein. |
| The tricks of the spirits: leaping, bursting, stealing balls, staring | `modules/streken/streken.tscn`, `modules/geesten/soorten/*.tres` | The groups per trick; a kind names its trick. |
| The arts of the kolver: pole vault, ball riding, an extra jump, burning and chaining balls | `modules/kunsten/kunsten.tscn` | A group per art. The web switches most of them on. |
| Uittreding: how high the lob must go, how long the mind stays, how many bolts and how fast | `modules/uittreding/uittreding.tscn` | The groups Leaving, Bolts and View. What a bolt does: the stroke `schicht` in `modules/slag/slag.tscn`; how it looks: `modules/ballen/bal_schicht.tscn`. |
| The Vlieger: how it flies, fuel, hail, the crash, the view | `modules/vlieger/vlieger.tscn` | The groups Flight, Fuel, Hail, Crash and View. A pellet is the stroke `hagel` in `modules/slag/slag.tscn`. The sling is a tower like any other: `modules/torens/vlieger.tscn`. |
| Friendly fire: how hard a ball, an impact or a tower pushes a kolver | `modules/stoot/stoot.tscn`; `shot_mass` and `shove` on a tower | The groups Bump, Footing and Impact of a stroke. Take `stoot` out of the `rules` of a level and nobody is pushed there. |
| What a wave pays, the pause between waves, more players | The same | `wave_bonus_*`, `eb_seconds`, `count_per_extra_player`, `hp_per_extra_player`. |
| A kind of spirit: hp, speed, reward, how many lives it takes, gait | `modules/geesten/soorten/*.tres` | Its properties. |
| A spirit's look, glow and hit shape | `modules/geesten/geest_*.tscn` | The model, `Raak/Vorm`, `glow`, `eye_glow`. |
| The rules for how a spirit walks, is hit, burns or is thrown back | `slarp/geesten/` | Code. See [The Slarp core](#the-slarp-core). |
| What a ball does to a spirit | `rules` of a level, module `geesten` | `damage_per_smak`, `pass_cost` (how many it goes through), the knock-back, `push_share`. Under Impact, what a Boogslag does where it explodes, at its first touch: `suck_radius`, `suck_metres` and `suck_seconds` (the pull), `impact_radius`, `impact_share` and `impact_edge` (the damage). What each stroke makes of these is on the stroke itself (`modules/slag/slag.tscn`). |
| A tower: cost, damage, rate, reach, what it eats, chill, splash, gust | `modules/torens/*.tscn` | The root's properties. |
| The rules for how a tower is built, eats, aims and shoots, and for the supply | `slarp/torens/`, `slarp/aanvoer/` | Code. See [The Slarp core](#the-slarp-core). |
| Where a tower may stand, the refund | `rules` of a level, module `torens` | `reach`, `road_margin`, `tower_gap`, `max_slope_deg`, `overlap_margin` (how far its `Vorm` shrinks before the check, so a deck may lie flush against it), `sell_refund`. |
| A piece to build with: cost, name, lock, look, shape | `modules/bouwsels/vlonder.tscn`, `glijbaan.tscn`, `glijbaan_afdaling.tscn`, `glijbaan_bocht.tscn`, `glijbaan_aanloop.tscn`, `tokkelbaan.tscn`, `springplank.tscn`, `trap.tscn`, `ladder.tscn` | The root's properties (a zipline's `min_length`, `max_length` and rope too), the model, the collision shapes. |
| How finely the mouse wheel turns a piece on open ground | The same scenes | `turn_step` on the root, in degrees (15 on the glijbanen, 90 elsewhere: quarter turns only). |
| How near an end of a long piece on open ground must be to a free end to join it | The same scenes | The root's Joining group: `pull`, in metres (1.5 on the glijbanen, 0 elsewhere: only what you aim at is joined), and `pull_angle`, how far the two ends may face off, in degrees. |
| How a zipline ride feels: catching, hanging, sliding, letting go, the hook | `modules/bouwsels/tokkelbaan.tscn` | The root's Grabbing, Hanging, Sliding and Hook groups (`grab_below`, `grab_reach`, `hang`, `slide_gravity`, `drag`, `release_hop`, `hook_speed`, ...). |
| How hard and how often a launcher throws, its kick | `modules/bouwsels/springplank.tscn` | `launch_speed`, `relaunch_seconds`, `kick_squash`, `kick_seconds`; the `Veer` box is where the feet must come for it to fire. |
| How a ladder climbs: taking hold, speeds, the step over the top, letting go | `modules/bouwsels/ladder.tscn` | The root's Climb, Over the top and Letting go groups (`climb_speed`, `descend_speed`, `grab_speed`, `hold_distance`, `over_height`, `release_away`, `regrab_seconds`, ...); the `Klim` area is where a kolver takes hold. |
| How pieces join, and where towers and scenery offer a join | The piece scenes; the tower scenes (`Rand*` on each side of `Vorm`); the house scenes in `sfeer/` (`Deur`) | Move or turn the sockets (`Marker3D` nodes with `aansluiting.gd`; +Z points out) and set their `kind`, `fits`, `twists` and `width`. Any node in the scene tree with such a socket under it offers a join, so a socket in another scene or under any node of a level works the same way. |
| How far a piece stretches to close a gap that almost fits (a row of decks built toward a tower off the grid) | The piece scenes; `rules` of a level, module `bouwsels` | The root's Stretching group: `stretch_shorter`, `stretch_longer` (along the line between two opposite sockets), `stretch_aside`, `stretch_rise` (how far the far end may move), in metres; all zero means the kind does not stretch (the vlonder: 1.75, 1, 0.4, 0.4, so from a plank a quarter metre long to a deck of 3 m). `stretch_cut_share`: the model of a stretched piece is cut to measure (`maatwerk.gd`), and a part of it that runs along at least this share of that line (planks, a beam under them) is sawn shorter or goes on with the same planks again, so its paint keeps its scale; a shorter part (a post, a beam across) keeps its size and moves along. On the module, `stretch_angle`: how far the socket it reaches may face off, in degrees. |
| The rules for how pieces join, stretch and may stand | `slarp/bouwsels/` | Code. See [The Slarp core](#the-slarp-core). |
| How a glijbaan is drawn out: how short and long, how far it bends, rises and slopes, what a metre costs | `modules/bouwsels/glijbaan.tscn` | The root's Drawing out group: `drawn` (two clicks: its beginning and its end), `draw_step` and `lift_step` (metres its length and the height of its far end go in), `draw_bend` (degrees it may head off from the edge it begins on; its far face turns twice as far, and where two such pieces meet the line kinks by what both head off: 7.5, so 15 at most, like the bocht) and `draw_bend_step`, `cost_by_length` (the share of `cost` that goes with its length). Its range comes from the Stretching group: `stretch_shorter` 6 and `stretch_longer` 8 from the 8 m it is made (2 to 16 m), `stretch_rise` 4, `stretch_slope` 30 (degrees, so a short one does not stand on end). A kind that bends leans to reach a socket, as far as `draw_bend` or the module's `stretch_angle`; its `stretch_aside` then does not count. |
| Which pieces, the grid, reach, how high a piece must cross a road, the refund | `rules` of a level, module `bouwsels` | `pieces` (in the order the build menu lists them within a group), `snap_radius`, `grid`, `road_clearance` (metres between the road and the lowest solid part of a piece over it; 3 lets every spirit pass, 100 forbids building over roads), `reach`, `overlap_margin`, `max_pieces`, `refund`. |
| The build wheel's groups and their order, how it steers | `modules/bouwmenu/bouwmenu.tscn` | `wheel_groups` (id, label, picture; the first is on top, then clockwise), `rest_group`, and under Wheel `steer_pixels` (mouse pixels from the middle to the cards), `dead_zone` (the seal, where a twitch chooses nothing), `kinds_from`, `kind_step_deg`, `kind_step_max_deg`, `tap_seconds` (a shorter press puts away what is in hand). A tower or piece joins a group through the `category` on its own scene. The key is the action `bouwmenu_wiel`: `Q` unless the Input Map has it. |
| The build wheel's look and motion | `modules/scherm/bouwwiel.tscn`, `wielvak.tscn` (a card), `wielgroep.tscn` (a group's name) | The root's Size, Colours and Motion groups (`radius`, `caption_gap` for the text block beside it, `needle_short`, `group_alpha`, `open_seconds`, `fan_seconds`, ...), the nodes (`Uitleg` is the text block). |
| The panel that shows what is in hand | `modules/scherm/hand.tscn`, `slagvak.tscn` (another stroke beside it) | The nodes, and on the root `ready_text`, `resting_text`, `too_dear_colour`, `seal_colour`. The ring of a resting club is on `speelbeeld.tscn`, node `Vizier` (`rest_radius`, `rest_colour`). |
| Where the book opens | a `Gildetafel` in the level; `modules/scherm/scherm.tscn` | On the piece `reach`, `reach_height`, the Sign and the Lantern group. On the module, Guild table: `table_opens_book`, `table_visit_ends_seconds`, `table_text`; and `pick_class_at_start`. |
| A class: bonuses, text, look, colour | `modules/ambachten/*.tres` | `mods`, `look` (a figure from `modules/kolvers/figuren/`), `color`, the texts. Add a class to the `ambachten` list in `ambachten.tscn` and give it a start node in the web. |
| How a figure moves: stride, blends, hip turn, lean, wind-up | `modules/kolvers/figuren/pop.tscn`; the scenes of the classes inherit it | The root's properties, and the `Beweging` tree: which clip plays when. All share `figuur_boom.tres`. |
| The movements themselves, and the doll's parts | `art/kolver_pop-NN.crocotile` | The Theatre acts and the prefabs, then publish again. See "A figure that moves". |
| What makes a kolver swing or hammer | `rules` of a level, module `kolvers` | `gestures`: a bus event, the key that holds the peer, the gesture. |
| The growth web: nodes, bonuses, what they show on the doll, links, where they stand | `modules/aanwas/groeiweb.tres` | Each node's `mods`, `shows` (a name of `trimmings` or `accents` on `pop.tscn` and an amount), `links`, `position`, `size` and `start_for`. `maak_web.slarp` beside it lays out a new web from its tables (and overwrites edits). |
| The guild's tree, experience and points | `modules/aanwas/aanwas.tscn` | `gildeknopen` (each with `requires`, `requires_any`, `needs`: how many of those, `keuze`, `cost`, `unlocks`, `mods`); experience and points under Levels, Experience and Team. |
| The purse: starting coins, picking up, the sweep | `rules` of a level, module `schatkist` | `start_coins`, `pickup_radius`, `sweep_rate`. |
| A level | `wereld/`, in the editor | Draw each `Pad`, move houses and trees, the `Have`, `Ader` and `Bouwverbod` markers. |
| What the team must keep | The `Have` in the level | `lives`, `one` and `many` (the words), `icon`, `taken` (what a spirit is seen to carry off). Its child `Stukken` holds one node for every life. |
| What the team may spend before the first wave | `rules` of a level | `start_points` and `start_team_points` on `aanwas`, `start_coins` on `schatkist`. |
| The art direction: the rules, the palette, the hours | `docs/design.md` | Read it before changing anything a player sees. `tools/keur_stijl.slarp` checks its rules, `tools/toon_sfeer.slarp` photographs the levels. |
| The look of a level: sky, sun or moon, mist, colour grade, lens, what drifts in the air | The hour the level instances as `Licht`: a scene in `sfeer/` such as `zeeochtend.tscn`, `veennacht.tscn` or `stormnacht.tscn` | The root's groups Sky, Sun, Weather, Mist, Grade, Light (`bounce`, `contact_shade`), Lens and Zweefsel; they work live in the editor. Change the scene for every level of that hour, or the `Licht` node in one level for that level only. |
| What the picture may cost: the settings behind the button Beeld | `sfeer/beeld/laag.tres`, `midden.tres`, `hoog.tres`, `lantaarn.tres` | How many fires throw shadows (`shadows`, `moving_shadows`), bounce light, mist, mirroring, `sharpness` and `most_lines` (the pixels the world is drawn in). `--beeld=hoog` after `--` picks one for one run. `lantern` lets [the lantern](#the-lantern) draw. |
| What every hour shares: shadows, bounce light, how the glow spreads | `sfeer/uur_basis.tscn` | `Lucht` (the Environment), `Zon`, `Grondnevel`. The hour lays its own values over these. |
| The sky's painting: gradient, sun or moon, clouds, stars, the bank of haze on the horizon | The `sky` material of an hour; `sfeer/lucht.gdshader` | The material's parameters. `horizon_haze` and `horizon_haze_height` lay a bank of haze on the horizon; the hour gives it its `haze_colour`, so what is far off fades into the sky. |
| How the ground is painted: grass, hay, earth, mud | A `Veld` in the level | The Colours group: the tones, `hay_amount`, `relief` (with the lantern also how high the turf stands), `sheen`. |
| How the cobbles are painted | A `Straat` or `Plein` in the level | The stone tones, `stone_warm`, `joint`, `dome`, `damp`, `puddles` (they mirror the lamps), `moss`, `moss_amount`. |
| A lantern's pool of light, the glow and the mist of the spirit gate | `sfeer/lantaarn.tscn`, `sfeer/geestenpoort.tscn` | The `Licht` node. `Nevel` is the mist. |
| The weather: the wind and its gusts, the shade of the clouds, blowing sand | The hour the level instances as `Licht` | The root's group Weather: `wind_direction`, `wind`, `gusts`, `cloud_shade`, `cloud_size`, `sand`, `sand_colour`. How much land lies in shade follows from the sky's `cloud_cover`. Only the lantern shows it. |
| How far a plant bends in that wind | `SWAY` in `sfeer/model_materiaal.gd` | Metres sideways for each metre up at 10 m/s, by the name of the model. Then `tools/herimporteer_modellen.slarp`. |
| How much light shines through its leaves | `THIN` in the same file | 0 to 1, by the name of the model: 1 is as bright from behind as from the front. Brown paint is wood and stays dark. Then `tools/herimporteer_modellen.slarp`. Only the lantern shows it. |
| How a flame wavers and how its shadows move | Any light with `sfeer/vuurlicht.gd` (the lantern, the kolver's own `Lantaarn` in `modules/kolvers/kolver.tscn`) | `flicker`, `speed`, `sway`, `sway_within`; `housing` names the model that holds the flame, which then throws no shadow in fire light. |
| The flash of light of a hit, a blast or a spirit that appears | `modules/effecten/vonken/*.tscn` | The `Lichtflits` node: its colour, energy and range; `flash_seconds` on the root. |
| Which lamp-coloured panes are windows with a room behind them, and how deep | `ROOM` in `sfeer/model_materiaal.gd` | Metres, by the name of the model. Then `tools/herimporteer_modellen.slarp`. Only the lantern shows it; elsewhere a pane glows evenly. |
| The mist of a level: how thick, how high, its colour | The hour the level instances as `Licht` | `mist` is in the air everywhere, `ground_mist` and `ground_mist_height` lie on the ground. `mist_glow` is how much the sun or moon lights it, `mist_forward` how much stronger it glows around a light than beside it. More of either mist hides spirits that are far off; more `mist_forward` shows them again by their glow. |
| How far a spirit's glow carries in mist | A spirit's scene in `modules/geesten/` | `mist_glow` in the group Glow. |
| The warm light from the windows of a house | `sfeer/huis_klein.tscn`, `huis_scheef.tscn`, `huis_trapgevel.tscn`, `waag.tscn` | The lights under `Ramen`. |
| How the models are painted: how deep the paint's relief is, how dark and wet, how lamps glow | `sfeer/model.gdshader` | The defaults of the groups surface (`relief`, `cavity`, `roughness`, `wet`), grade (`value`, `saturation`), paint (`foot_shade`, `damp_stain`, `facet_variation`) and lamp (`lamp_glow`, `lamp_flicker`). Every model follows. |
| How a model's flat atlas becomes weathered paint | `sfeer/model_materiaal.gd` | The constants at its top: `SCALE` (texels per atlas pixel), `WANDER`, `BLOTCH`, `STREAK`, `SPECK`, `STEEPNESS`. Run `tools/herimporteer_modellen.slarp` after a change. |
| How much one placed model differs in tone from the next | A `Model` or `Strooisel` in the level | `variation`. |
| The water | The `Water` piece in the level | Its colours, `clear_depth`, `facet_size`, `wave_height` and `flow`. |
| The screens: play, book (where a class is chosen too), end | `modules/scherm/*.tscn`, `sfeer/papier/thema.tres` | The controls; fonts and colours in the theme. The book's maps are `webkaart.tscn`: node sizes, zoom limits and the colours of held, open and closed nodes. |
| Effects and sounds, and what sets them off | `modules/effecten/effecten.tscn` | The `effects` list: a bus event, a scene from `vonken/`, a sound from `geluid/`. A sound stays out exactly when the music answers the event with a stinger; an event in `stings` needs none. |
| Which track a match plays, and how loud | `rules` of a level, module `muziek` | `track` (the id of one in `tracks`), `volume_db`, `ceiling_db`, `autoplay`. |
| How the music follows the match | `modules/muziek/muziek.tscn` | How far: `flood_share`, `progress_curve`, `leave_every`. How hard: `spirits_full`, `spirit_weight`, `loss_weight` (lives lost), `leak_kick`, `rise_seconds`, `fall_seconds`, `memory_seconds`, `memory_share`. Between the waves: `rest_rise_seconds`, `rest_fall_seconds`, `flood_bend` (how far the tempo may bend to land a wave on its bar), `after_match`. `stings`: which bus event sets off which stinger; `rest_stings`: the same, heard only in a lull. With others: `cushion`. |
| A track: its acts, phrases, parts, endings | `modules/muziek/stukken/*.tres` | See "The music". |
| An instrument of the music | `klanken/*.tres` | Its bank, or samples of your own, and their notes, the oscillator, envelope, filter and dirt, and in Mix `gain`, `pan`, `reverb`, `delay`, `pump`, `voices`. |
| A voice, or a mood, of the talking orchestra | `modules/muziek/stemmen/*.tres`, `modules/muziek/gemoederen/*.tres` | See "The orchestra talks". A new one also goes in the list of the node `Babbel` in `modules/muziek/muziek.tscn`. |
| How loud talk is, how far the music gives way, how far one hears it | `modules/muziek/muziek.tscn`, node `Babbel` | `loudness`, `stand_out_db`, `give_way_db`, `give_way_loud_db`, `at_once`, `near_metres`, `far_metres`, `gesture_loudness`, `gesture_rest`. |
| The music room: its made-up matches, its words and layout | `modules/muziekkamer/wedstrijden/*.tres`, `modules/muziekkamer/muziekkamer.tscn` | A match: `seconds`, `waves`, `won`, and the curves `spirits` and `leaks` over its length. |
| The score in the music room | `modules/muziekkamer/muziekkamer.tscn`, node `%Partituur` | `staves` (each a `Notenbalk`: its name, clef, ink, `instruments`, and where drums stand), the sizes, the ink, `unsteady` and the blots, the words. The signs are the font Veennoten: a part of Bravura under the OFL, see `sfeer/papier/letters/OFL-Veennoten.txt`. |

A property changed on a module inside a ruleset scene is kept in that ruleset
only; the module's own scene holds the defaults.

**While the game runs** (started from the editor), changes sync to it when
Debug, Synchronize Scene Changes is on: move a house or change a stroke's
loft in the editor and the running game follows. The Remote tab of the scene
dock does the same for anything, without saving. Properties marked "read
once" in their tooltip apply from the next match. Nodes added while running
may need a restart to show.

### Movement

Kolvers move like in Quake and Source: bunnyhopping, air strafing, surfing on
steep slopes, stairs and crouch-jumping. The core does it
(`slarp/kolver/kolver.slarp`), after
[SUCC](https://bearlikelion.github.io/SUCC/) 0.2.0 (MIT, its licence is beside
it): each tick `kolver.gd` tells it how the kolver stands and what the brain
wants, and gets back how it stands then. The body is an upright cylinder, as wide
and high as the config says. `blik.gd` smooths what is seen of steps and crouches,
and `kijker.gd` is the camera.

`kolver_loop.tres` is our tuning. To try another feel, put one from
`modules/kolvers/lopen/` (Quake, Half-Life, Quake 2, Half-Life 2, SurfsUp) in the
`config` property of `kolver.tscn`. The mouse is not in it: use
`mouse_sensitivity` on the `kolvers` module.

`max_air_speed` is 0.762, as in the Quake and Source presets. It caps how
fast strafing in the air adds speed, and so how fast holding strafe climbs a
surf face: 0.76 m/s up the face. A glijbaan's ridge is level, so a kolver
that only holds strafe reaches the ridge in about a second. A surfer feathers
the strafe key and looks along their speed; then the strafe turns the speed
instead of cancelling it, and the height given up on the face comes back as
speed. `tests/surf_module.gd` measures all three ways.

**The bog.** Ground in group `drassig` (a `Veld` with `boggy` on) holds a
kolver fast, except where a piece in group `vaste_grond` covers it (a `Plein`,
a `Straat` with `firm` on). Houses, models, blocks and built pieces are firm.
Each tick the local kolver looks at what is under its feet. In the bog:

- it keeps `bog_speed` of its run speed (0.08, about half a metre a second);
- it keeps `bog_jump` of its jump height (0: the jump key does nothing there,
  or holding it would hop across faster than wading);
- a landing from the air keeps `bog_landing_keep` of its horizontal speed;
- a blast still throws it out.

The core works out run speed and jump height from the config, the bonuses
(`loop.snelheid`, `loop.sprong`, `loop.dras`) and the ground. It scales
`stop_speed` with the bog too: below it friction takes a fixed bite each
tick, and a slow run could not win that back. A deck's top is 0.5 m up and
`step_height` in `kolver_loop.tres` is 0.55, so a kolver walks onto a deck from
the square and wades back onto one out of the bog; a stacked deck (1 m more)
takes a jump from a deck and is out of reach from the bog.

**The mist on the bog** shows a player where it is. The boggy `Veld` lays one
flat sheet over itself, and its shader draws a few thin, glowing veils above
each other in it. The sheet reads a map the `Veld` makes of the places a kolver
would sink in: the field, minus its hole, minus what a firm piece covers, minus
ground under a `Water` sheet. The map holds the distance to the edge, so the
mist ends softly there; `mist_at(point)` tells how much may lie at a place. It
is made again with the field; in the editor also when a `Plein` or a `Straat`
changes. A headless host builds none. Where a kolver wades, on every peer
(`in_bog_now()`), the kolvers module tells the bog with `stir(points)`: the
veils twist, part and light up there and close behind it.

**Built pieces move a kolver** through the `kolvers` service: a launcher
calls `launch_local(change, cancel_fall)`, a zipline hands the kolver to a
carrier with `carry_local`. While carried, the kolver goes where
the carrier says and stops at anything solid, and other peers see it in the
air.
The bouwsels module decides when: a kolver in the air catches a rope on its
way up from as far as `grab_below` under it, otherwise only when its hands
pass the rope, and the core carries it (`slarp/kolver/ritten.slarp`). A launcher fires
when the feet of the local kolver are in its `Veer` box, once per `relaunch_seconds`. A
kolver in a ladder's `Klim` area takes hold when it walks toward the ladder
(at least `grab_speed`, slow enough for the bog) or is in the air looking at
it, and the core carries it along the ladders hung in one
column, with no gravity. A ladder is not solid; X finds it where the
look meets its `Klim` box. A trap is only a sloped slab under
its steps (26.6 degrees, a floor it can walk on), so it needs no code.

### Building a level

A level is a file in `wereld/`: its rules, what is told of it and the place itself
([werkplaats.md](werkplaats.md) has the form). Make a new one in the editor, or duplicate
one, and add things to it. In the files the names are small: `Heuvel` is `heuvel`.

| Piece | What it is |
| --- | --- |
| `Blok` | One box: ground, wall, dike, ramp, kerb. `solid` off makes it paint. |
| `Huis` | Walls, a stepped gable and lit windows on its +X side. |
| `Toren` | A hollow tower with a door on its +Z side. |
| `Model` | A model made in Crocotile, from `modellen/`. `solid` off lets things through. |
| `Startplek` | Where a kolver appears. Up to six, used in tree order. |
| `Kegelveld` | A block of pins; shows ghost pins in the editor. |
| `Heuvel`, `Dijk`, `Golving` | Hills, dikes and rolling ground. They shape the `Veld` under them; `meets` says how two of them join. |
| `Pad` | The road the spirits take: a Path3D with a `width` and a `lane` number, drawn on the ground. No tower stands on it; build pieces may cross high above it. |
| `Have` | What the team keeps, where the roads end: barrels, villagers, lights. How many are left are the lives. |
| `Ader` | A vein that gives balls of one `stof`: `ijzer`, `turf` or `barnsteen`. |
| `Nestplek` | A nest of an attack, or its heart. |
| `Slaper`, `Agendaplek` | A sleeping spirit to practise on, and a place the agenda points at. |
| `Gildetafel` | The guild table with the guild's book: in a level that has one the book opens there and nowhere else. Put it near the start places, its +Z side toward the reader. `reach` is how near a kolver must stand; a yellow disc shows it in the editor. |
| `Bouwverbod` | A circle where no tower may be built. Decks and other pieces may, unless `forbids_pieces` is on. |
| `Aanleg` | A row of spots where a build piece may stand: the start of a way out from a quay, a platform, a jetty. Its +Z points away from the firm side; `length` and `spacing` set the row. Shows yellow dots in the editor. |
| `Veld` | The ground: grass that wears to earth beside every `Pad` and sinks along every `Sloot`. `boggy` makes it a bog that holds a kolver fast, under a low, glowing mist (the Mist group) that stops at firm pieces and open water. |
| `Sloot`, `Water` | A stream or ditch drawn like a road, and the sheet of water that fills it. |
| `Straat`, `Plein` | Cobbles along a `Pad`, and a cobbled square. Paint only. `firm` makes a boggy `Veld` under them firm: on for a `Plein`, off for a `Straat`. A `Plein` with `build_from_edges` on offers a row of spots just inside each edge, like an `Aanleg` (`spot_spacing`, `spot_inset`). |
| `Tochtpoort` | A gate to a chapter, or back to the hub when `chapter` is empty. Its +Z is the side you come from. |
| `Kaarttafel` | The map table: standing at it opens the map. |
| `Lesbord`, `Kiempunt`, `Korpsklok` | A sign, a point of the race, and the bell at its end. |
| `Prater`, `Praatvat` | One who talks, with the orchestra for a voice; and a barrel with one inside, for a ball to hit. See "The orchestra talks". |
| `Muur`, `Metsel`, `Wenteltrap`, `Steektrap` | Walls with openings and stairs, for a house to climb in. |
| `Schip` | A ship that lies far out and sails in along its line for the first wave of its `lane`, or for the wave in `opens_wave`. |
| `Steiger`, `Keienweg` | A jetty or bridge on posts, drawn as a line, that can carry a `Pad`; and cobbles along a road over hills. |
| `Bouwdak` | A roof or wall top where towers may stand. |
| `Stadslicht` | One light of a town, under the `Stukken` of a `Have`. It goes out when it is lost, and the houses in `windows` go dark with it. |
| `Zee` | A `Water` with a swell and zeevonk in its waves. |
| `Kroniek` | A board that shows the campaign's story. |
| `Strooisel` | Strews one model over a circle: grass, flowers, bushes. Keeps off roads and water. |

The box pieces build themselves from their properties, for blocking out. What can stand in
a level is what `wereld/soorten.slarp` knows. Solid for kolvers and balls is every
StaticBody3D on physics layer `world`, with its CollisionShape3Ds (see
[The physics](#the-physics)).

The unseen walls round a level stand in a `map` named `Rand`. The Vlieger goes
through what is in there, and bursts on the far field behind it (a `Veld` with
`solid` off). Walls under another name stop it in the air.

A ball that comes within `reach` metres of `ear()` strikes what is in group
`balbel`, such as `Etensbel` and `Praatvat`: every peer calls its `strike()`.

A new kind of piece is a `@tool` script in `bouwdoos/` that builds itself with
`bouwdoos/kit.gd`; `blok.gd` is the shortest example. A new kind of marker is
a node that adds itself to a group; a module finds it with
`arena.markers(group)`. Its exported numbers come in the editor with
`tools/schrijf_soorten.slarp`, which writes `wereld/soorten.slarp` again.

### A campaign

A campaign (a *veldtocht*) is a hub, a row of chapters and a story. The hub
and every chapter are ordinary rulesets, and the module `veldtocht` takes the
whole session from one to the other:

1. **A chapter.** Make a level with the module `veldtocht` in its `rules`, with the
   campaign in its `campaign`, and a ruleset in `rulesets/` that names its file. Without that module nobody would come back, so the chapter stays
   shut. It is won or lost when its waves or its attack are (`waves.phase`).
2. **Its place in the story.** Open the campaign (`veldtochten/*.tres`), add a
   `Hoofdstuk` to `chapters` and fill in its `id`, `title`, `place`, `ruleset`,
   what it `requires` (ids of chapters to win first) and its texts. While the
   ruleset does not exist yet the map says that it is not open.
3. **Its place on the map.** `map_at` is where its mark stands on the picture
   in `map`, from 0 to 1. `advance_points` and `advance_team_points` are what
   a player gets who starts there without having played the chapters before.
4. **A new campaign.** Make a new resource of type `Veldtocht` in
   `veldtochten/`, set its `id` and `hub`, and give the hub's `veldtocht` node
   and those of the chapters that file.

With `in_one_go` on, winning a chapter leads to the next one, and what
everybody learned goes along. Losing, or winning the last one, leads back to
the hub, and both trees start empty again.

The host keeps the progress: which chapters are won, and with how many lives
at best. It is saved in `user://veldtocht-ID.json`; guests see the progress of
the host they play with. `--veldtocht-bestand=PATH` uses another file, and
`--veldtocht-bestand=geen` none. `--veldtocht-terug=0` leaves everyone in the
chapter after a win or a loss, with the button to play again; the tests use it.

### Making a model

Models are made in [Crocotile 3D](https://crocotile3d.com), by hand or by an
agent through [Crocbrain](https://github.com/AleisterCodely/Crocbrain-Crocotile-3D-MCP),
its MCP server.

1. Save the model as `art/NAME-01.crocotile`; each later version gets the next
   number. One unit is one metre, and the origin is on the ground.
2. Run `tools/publish_model.slarp NAME`. It checks the newest revision and writes
   `modellen/NAME.glb`, with every Theatre act of the model baked in as an
   animation of that name. Name acts after `NAME` to bake only those.
3. Put a `Model` piece in a level and pick the `.glb`.

`tools/toon_model.slarp NAME` photographs a published model in the game's light
beside a 1.8 m post, to check its size and colours. `tools/maak_plaatje.slarp
NAME` renders its picture for the screens into `modellen/plaatjes/`;
`tools/maak_plaatjes.slarp` holds how each picture was made and renders them all
again.
`tools/maak_geluid.slarp` makes the sounds in `geluid/`.
`tools/verzin_plaatje.slarp OUT.png "PROMPT"` makes a picture from a prompt with a
local image model, for textures and the interface. It adds no style of its own.

### The look

`docs/design.md` is the art direction, het Zwarte Veen: a grim marsh town of
old Holland in the dark, low-poly and painted in coarse grains, lit by fire
and moon with the light of a game of today. It has the rules, the palette
(`sfeer/palet.gd` in code) and photographs of the look in `docs/stijl/`. Three things
carry it.

**The hour.** A level instances one hour from `sfeer/` as its node `Licht`:
`zeeochtend.tscn` (a bright morning by the sea), `veennacht.tscn` (night over
the bog) or `stormnacht.tscn` (spring tide under the moon). The full list is
in the art direction.
An hour is one node with everything in its inspector: the sky
(`sfeer/lucht.gdshader`: gradient, sun or moon, clouds, stars, the haze on
the horizon), the sun or moon, the haze and the mist, the colour grade, how
much light bounces and how dark corners are, the lens and what drifts in the
air. It adds the nodes that do the work from `sfeer/uur_basis.tscn` when it
starts: an Environment with bounce light (SDFGI), contact shade (SSAO and
SSIL), mirrored light on wet ground (SSR), glow and volumetric mist. The mist
is volumetric, so every lamp has a halo in it and the shadows of houses and
trees cut the light into shafts. The lens (`sfeer/lens.gdshader`) darkens the
edge of the picture and gives it grain; it does not blur. The interface is
drawn over it. The thicker, lower mist that lies only on the bog belongs to
the boggy `Veld`. A level never has a sky or a sun of its own.

**Paint in grains, not blocks.** A model gets its material when Godot imports
it. `sfeer/model_import.gd` calls `sfeer/model_materiaal.gd`, which gives
every surface `sfeer/model.gdshader` and paints the model's flat 16-pixel
atlas anew at 64 texels a metre: each tile is enlarged with crisp edges, its
lines wander, and blotches, streaks along the grain and specks weather it.
From the same tile it makes a relief, so a plank's seam or a course of mortar
is a groove that a lamp rakes over. The shader shows these texels unfiltered:
you see grains of paint, never the blocks of the atlas and never a blur. The
ground and the cobbles are painted by their shaders on the same grid of
texels (`sfeer/korrel.gdshaderinc`), without a texture. `project.godot` names
the import script under `[importer_defaults]`, so a new `.glb` gets it too.
Godot does not import a model again because that script changed: run
`tools/herimporteer_modellen.slarp` after changing `model_materiaal.gd`, and
after pulling such a change. Shapes are low-poly and never voxels: round
things are turned (`lathe`), and `tools/keur_stijl.slarp` counts the stair faces
of every model.

**Light.** Fire is ours and amber, zeevonk is the spirits' and cyan, and the
moon is the only other light. In the model material a texel of the lamp
colour `#ffb84a` glows: paint a window or a lamp in that colour and it is
lit. The cyan parts of a spirit glow through `glow` and `eye_glow` on its
scene. A prop that gives light is a small scene with the model and its
lights, such as `sfeer/lantaarn.tscn` or `sfeer/huis_scheef.tscn`. Pick that
scene in the `Model` piece instead of the `.glb`. A fire light has the script
`sfeer/vuurlicht.gd`: it wavers, throws shadows that move, and names the
model that holds it as its `housing`, so a lantern does not stand in the
shade of its own cage. Every kolver carries such a light, a ball in flight
glows, and a hit, a blast and a spirit that appears flash (`Lichtflits` in
`modules/effecten/vonken/`). The lights of a house sit just outside its
window panes and have no shadow, so they warm the wall, the street and the
mist.

The water (`bouwdoos/water.gdshader`) is a calm surface of flat triangles.
The shader works the triangles out per fragment, so the sheet needs no mesh.
It mirrors the scene by marching the reflected ray across the screen, and
falls back to the sky where the ray finds nothing.

`tools/keur_stijl.slarp` checks what a program can check of the art direction.
`tools/toon_sfeer.slarp` photographs the levels into one sheet;
`UUR=nacht tools/toon_sfeer.slarp` shows them in another hour.
`tools/toon_model.slarp NAME` photographs one model by moon and fire, and
`LICHT=werk` in a plain light. `tests/rendertijd_module.gd` measures what a
frame of a level costs to draw and what each part of the light adds; its
header says how to run it and how far to trust it on a virtual screen.

### A figure that moves

Every kolver is the same model, the doll `kolver_pop`, built from
rigid parts hung on empty joints (the `gewricht`
prefab): `Heup` carries `DijL`, `DijR` and `Rug`; a `Dij` carries its
`Knie`; `Rug` carries `Nek` and each `Schouder`, then `Elleboog`, then
`Pols`, which holds the hand and the tool.
A joint has no turn at rest, so a key on it is the turn away from the rest
pose.

Each movement is a Theatre act that keys those joints: `sta-loop`, `ren-loop`,
`hurk-loop`, `sluip-loop`, `lucht-loop`, `opwinden-loop`, `slag` and `bouw`.
Godot loops an animation whose name ends in `-loop` and drops that ending, so
the game knows them as `sta`, `ren` and so on. The acts hold a key for every
frame, 30 a second, so in Crocotile a movement is easier to replace than to
nudge.

A figure scene in `modules/kolvers/figuren/` inherits the `.glb` and adds an
`AnimationTree`, `Beweging`, that mixes the clips; `figuur.gd` on its root
feeds the tree. Open the scene to play the clips and change the mix. The
kolver tells the figure how it moves on every peer: speed, crouch, on the
ground or not, the look up or down and the wind-up travel with its state.

- Another class: make a New Inherited Scene of `figuren/pop.tscn`, set its
  `coat` and its `kit`, and set that scene as the class's `look`. The tool
  it holds is a part of the doll's model: add it there, under the joint that
  carries it, and list it in `appears_at` of `pop.tscn` with 0, so that no
  other class shows it. Give the class an arm in the web.
- Another trimming a node can give: add the part to the model, publish it
  (`BUDGET=6000 tools/publish_model.slarp kolver_pop`; no doll shows every part
  at once), name it in `trimmings` of `pop.tscn` and put that name in the
  `shows` of a node, in `groeiweb.tres` or in the tables of `maak_web.slarp`.
- A figure that is no doll: make its model with the same joints and acts and
  publish it. Make a New Inherited Scene of the `.glb`, put `figuur.gd` on
  its root and add an `AnimationTree` named `Beweging` with `figuur_boom.tres`
  as its tree and the model's `AnimationPlayer` as its player.
- Another gesture: add the act, publish, add a OneShot node with the
  gesture's name to the tree, and an entry in `gestures` on the `kolvers`
  module for the bus event that sets it off.
- A figure without `show_motion()` and `gesture()`, such as a plain `.glb`,
  still works: it stands still and is squashed to crouch. One without
  `show_traits()` shows no growth, face or hat.

### The doll and its hat

`modules/kolvers/pop.gd`, on the root of `figuren/pop.tscn`, makes each
player's doll out of the one model. Crocotile made every part; the script
only shows, hides, scales, shifts and tints them, by the name of their node.
It is told four things about its player (`show_traits`), each by the module
that owns it, through `kolvers.set_traits(peer, traits)`:

- `taken`, from aanwas: how many nodes of the web the player took, without
  the start they were given. With none it is a blank of bare wood that holds
  its class's tool (`kit`). A part appears at its number in `appears_at`, a
  paint goes on at its number in `painted_at`, and the build goes from the
  blank everybody starts as to the doll's own, which it reaches at
  `own_shape_at`. A node taken in play pops the new parts in.
- `shows`, from aanwas: `{name: amount}`, the `shows` of those nodes added
  up. A name in `trimmings` is worn once its amount is 1; a name in
  `accents` makes its limbs that much thicker or leaner. Each big node has a
  trimming no other node gives, so a doll tells which way its player went,
  also into the arm of another class. `Groeiweb.traits_of(ids)` works both
  out. The level itself is not told.
- `face`, from hoeden: a number. Everything that makes a doll its own comes
  from it, the same on every peer: the size of head, nose, eyes, ears, belly
  and limbs, the brows, which of the four mouths, a moustache or none, and
  the colours of skin, hair and trousers. The coat is the class's colour.
- `hat`, from hoeden: a model to wear. It hangs on the head joint, as wide
  as the head.

The body's parts are painted almost white in the model, so the tint is the
colour you pick. Parts of the face hang under `Kop` and grow with the head;
what the coat carries hangs under `Romp`.

The hoeden module hands out the hats. Every peer asks the host for its hat
when a match starts; nobody gets a hat another player wears. A player keeps
their hat through a journey, and their choice and face in `user://hoed.json`
(`--hoeden-bestand=PATH`, or `geen` for no file).

Another hat:

1. Model `art/hoed_NAME-01.crocotile`. Its origin is the middle of the head
   at the hat line; the head there is 0.12 m in radius (0.13 with hair) and
   ends 0.075 m higher. The front faces +Z.
2. `tools/publish_model.slarp hoed_NAME`, then `tools/maak_plaatje.slarp hoed_NAME`
   for its picture.
3. Copy a `.tres` in `modules/hoeden/`, set `id`, `label`, `model` and
   `icon`, and add it to `hoeden` in `hoeden.tscn`.

A class's picture is a doll whose player took the class's whole arm of the
web: `tools/maak_plaatjes.slarp` names the nodes (`NODES`).

Publishing and the MCP server need Crocbrain once per machine:

```sh
uv tool install --python 3.12 "git+https://github.com/AleisterCodely/Crocbrain-Crocotile-3D-MCP@7691c5ec17536b39e28f612479cfde4cc1973e3f"
claude mcp add crocotile -- "$(command -v crocbrain)" --workspace "$PWD/art"
```

### The music

The music is not a recording. A conductor (`modules/muziek/dirigent.gd`)
writes it a bar at a time while it plays, from a track (a `Stuk`), and the
`muziek` module steers it with three numbers it keeps of the match:

- `progress`, 0 to 1: how far the match is. The ebb of wave n of N is
  (n - 1) / N, its flood adds `flood_share` of a wave. It picks the act.
  Each match track has three acts.
- `pressure`, 0 to 1: how hard it goes now. The spirits out against
  `spirits_full`, the share of the lives lost, a kick for every spirit that
  gets through. It rises in `rise_seconds`, falls in `fall_seconds`, and
  never drops under `memory_share` of how hard the last `memory_seconds` were.
- `rest`, 0 to 1: how much of a lull it is. 1 before the first wave and in
  an ebb once the last spirit is gone, 0 in a flood. From a half up the act
  plays its rest phrases instead of its own.

Each act turns the pressure into two axes with its own numbers: KRACHT (how
full: `force_low` to `force_high`) and WAAN (how mad: `madness_low` to
`madness_high`, and `madness_build` more over the end of the act, from
`build_from`). The tempo is `tempo`, plus `tempo_rise` at full pressure, plus
`tempo_build` over that same end. So an easy match hears the mild version of
every act, a match that goes wrong in the middle is loud in the middle, and
the end of the second act builds into the third whatever happens.

The time between the waves is music of its own. When a wave is beaten the
phrase is cut at the next bar line, the act's `cadence` closes it (two bars,
by the parts that name it), and its `rest_phrases` come round: other
material, played by the parts whose `tide` is the ebb, so drums and bass are
gone and the room opens. Which rest phrase is again a matter of pressure,
which remembers: after a clean wave the calm one, after a wave that leaked
the uneasy one. The act stays what it is all through the lull. Before the
first wave the same phrases play, for as long as the players build.

The music knows when the flood comes: the wave module's clock of the ebb.
At the first bar line of the lull the conductor counts the bars that fit in
what is left, bends the tempo by at most `flood_bend` (a twentieth) so they
fit exactly, and plays the act's `pickup` as the last of them. So the first
bar of the act's own phrases falls on the flood. That clock is the game's and
the bars run on the sound card's; how far the two differ (a hundredth or two
without a sound card, where the sound runs behind) is measured over the bars
of every lull and counted in. When that flood brings the
next act, its bridge is the run-up instead and the new act begins with its
wave. A flood that is called early has no run-up: the music goes over at the
next bar line. An act without rest phrases plays on through the ebb as
before. After the ending of a match the music plays on in rest phrases until
the next match (`after_match`): those of the first act after a win, of the
act it was in after a loss.

A track, in the inspector:

| Part of a `Stuk` | Is | Holds |
| --- | --- | --- |
| `instruments` | `Klank` | The sounds it plays on. |
| `acts` | `Bedrijf` | Key, scale, tempo, beats in a bar, the numbers above, its `phrases`, the `order` they come in and a `bridge` played on the way in from an earlier act. For the lull: `rest_phrases` and their `rest_order`, the `cadence` into them and the `pickup` out of them. |
| a phrase | `Zin` | `bars`, `chords` (one bar per `\|`: `i \| iv \| V7 \| i`, Roman numerals in the act's key), `lines` (named melodies the parts play) and the pressures between which it may be chosen. |
| `parts` | `Partij` | One voice: an instrument, a kind, a `line` or its own `patterns`, the `acts` and `phrases` it plays in, and a window on an axis (`from`, `to`, `fade`): the part comes in when the axis is inside it. `thresholds` pick a busier pattern as the axis climbs. Its `tide` keeps it to the flood, to the lull, or to neither. A cadence, a pickup and an ending are played only by the parts that name them in `phrases`. |
| `controls` | `Sturing` | A knob of an instrument or of the engine that follows an axis: a filter that opens, more distortion, more reverb. With a `tide` it works only in the flood or only in the lull; of two on one knob the later wins. |
| `stingers` | `Steek` | A few notes set off by a bus event, on the next beat and in the chord of that moment. `<1 3 5>` in one climbs a step each time it sounds. |
| `ending_won`, `ending_lost` | `Zin` | Played when the match ends, by the parts that name that phrase. |

The form moves at the seams. At the end of a phrase the conductor takes the
next of the act's `order` whose pressures fit. When the progress crosses into
another act it leaves the phrase at the next bar that divides by
`leave_every`, by way of the bridge. Parts change at bar lines only (a part
with `enter_every` 4 waits for a fourth bar), with some slack, so a pressure
that wavers does not make a part stutter. The random choices come from the
track's `seed`: the same match gives the same music.

All players hear the same music. The host's conductor decides every bar and
sends it as one small message: the track, the phrase, the bar, the tempo, how
full and how mad, and which parts play. A guest writes the notes from that,
and they come out the same. Every message stands alone, so somebody who joins
halfway plays along from the next bar. A guest is behind the host by the way
of the message and `cushion` (0.08 seconds that a bar lies ready, against a
late packet), and stays there by bending its tempo by at most a fiftieth, or
a twelfth for the bar or two in which it got ahead of the host.
When a message comes too late the guest plays on by itself, the next bar of
the phrase with the same parts, and takes up the host's at the next bar line;
after four bars without a word from the host it falls silent. The stingers
are each player's own: they answer what that player sees. A host without
sound (`--muziek=uit`, headless) conducts all the same, on a clock alone, so
its guests hear music.

**Who plays it.** Nobody strikes a note on the beat to the millisecond, and an
orchestra that does sounds uncanny. So every instrument has a player, who drifts
a little off the beat, hears it and comes back, within a beat and over whole
phrases at once, each by themselves. Whoever hurries also plays louder; the
first beat of a bar is a little firmer; a phrase swells and lies down; the tones
of a chord do not fall quite together. The tempo gives too, and takes its time
over the last bar of a phrase. The machine does none of that: a kick, a piston or
a saw bass is dead on the beat, and as `madness` rises it drills whoever plays
along with it. The more machine, the straighter the orchestra.

| To change | In | Is |
| --- | --- | --- |
| A player | `Klank`, group Player | `loose` (how far off the beat, typically; 0 is a machine), `behind` (below 0 it comes in early, as a choir must to be on time), `touch` (how much the hand does to the loudness; nothing on an organ) and `cents` (how far off the pitch). The table `PLAYERS` in `tools/schrijf_klanken.gd` writes them. |
| One part of a player | `Partij`, group Feel | `loose` and `wander` on top of the player's own, and `roll`, a chord from low to high. |
| A whole track | `Stuk`, group Players | `human` (0 every note as it is written, 2 twice as loose) and `breath`, how far the tempo gives. |
| All music, while it plays | `human` on `modules/muziek/muziek.tscn` | Over what the tracks say. In the music room it is the slider Speelhand. |

A player strays 7 to 12 ms, a band player 3 to 5. A new instrument has 0: it is a
machine until you say who plays it. The rule is `slarp/muziek/speler.slarp`. A
deviation belongs to a player and a place in the music, so all peers hear the
same performance, to the fraction of a tick. The players sound 45 ms behind the
clock, or nobody could come in early at a bar line. The score in the music room
shows the notes as written.

Lines and patterns are written in one notation (`modules/muziek/patroon.gd`):

```
5 3 4 5 | 8 7 5 ~     bars of even steps; ~ rests, _ holds the note before it
5 [3 4] 5 8           a group shares one step
[1,3,5] ~ x*4 x@3     together; four times in its step; three steps wide
<5 [5 6]> 3 x? x(3,8) in turn per round; half the time; 3 hits spread over 8
```

A number is a step of the scale (`TOONLADDER`) or a tone of the chord of that
moment counted from its bass (`AKKOORD`); `+` and `-` move it an octave, `#`
and `b` a semitone, `!` accents, `'` cuts it short. `x` is a whole chord
(`VLAK`) or a hit on the part's `note` (`SLAG`), `X` a loud one, `o` a soft
one. `Dirigent.problems(stuk)` lists what is wrong with a track: a word that
means nothing, an instrument or line that is not there.

A drum can be out of tune. The kick, the boom, the kettle, the clap and the
piston each ring at a note, the one their sample is named after. A part that
strikes one has `follow_key` and that note as its `note`: every hit then
moves to the nearest note that bears the name of the act's key, so the kick
of an act in E rings at E and that of an act in D at D.

The tracks are `zomeravond` (a music box that turns into a machine),
`dwaallicht` (a fiddle at the stones, the same) and `windeken`: the lute
piece Windeken, ascribed to Joachim van den Hove, as it stands in tablature,
then as a dance with a harpsichord, then in D minor by a metal band, with
the runs of the lute as its solo. No ruleset names `windeken` yet: hear it
in the music room or with `--muziek=windeken`.

Their lulls: in `zomeravond` the music box by itself over the harp, then the
oboe with a clock that ticks on, then the machine idling under a box that
skips; in `dwaallicht` a drone, glass and a far bell, then the flute alone
over the harp, then the bells tolling over the stones; in `windeken` a
prelude for the lute, then lute and harpsichord answering each other a bar
at a time, then the band stopped, a clean lute under long notes of the lead
guitar. A wave that let nothing through gets a flourish (`foutloos`), and
what the players do in a lull is heard in the key of the moment: a tower
built or sold, amber picked up, each a note of the chord
(`rest_stings`). In a flood, or without music, those have a sound of their
own (`modules/effecten`). What the music always answers has none: a wave that
comes or is beaten, a life lost, a level, an unlock, the end. The service's
`answers(event, data)` tells whether the music answers an event at this moment.

`springtij` starts with a single wordless voice singing *Belle qui tiens ma
vie*, a secular love song from [Arbeau’s 1589 dance manual](https://www.loc.gov/item/55003658/).
The score in `tools/schrijf_stukken.gd` transcribes the four voices and drum
rhythm from [Peter Chubb’s public-domain MIDI](https://www.mutopiaproject.org/cgibin/piece-info.cgi?id=1)
([local copy](../tools/muziek/belle.mid)). The upper three voices sing an octave
lower. The bass drops an octave on the last repeat’s opening B-flat to
stay clear of the alto. Pairs of 2/4 bars make one 4/4 bar. The guitar
answers the choir over a dotted echo, and the drum pattern passes to the
muted guitars and double kick. Between waves the outer voices sing in
long notes. Choose Springtij in Muziekkamer or run with `--muziek=springtij`.

`gildehof` is the piece of the hub, and not a match: one act, no ending.
Its lull is what plays there, a quiet round of a little over five minutes:
music box and lute with a strain of the other tracks, an echoing guitar in
E minor that slowly gathers bass, strings and soft drums, the recorder, then
glass, bells, choir and flute over one low G, and the lute again. Its own
phrases are a dance for when spirits walk the range.

To write a track, copy one in `tools/schrijf_stukken.gd`: there the tracks
are text, with what each part is for, and
`godot --headless --path . -s tools/schrijf_stukken.gd -- NAME` saves one as
`stukken/NAME.tres`. That replaces what was changed in the inspector, so keep
a track in one of the two. Add the `.tres` to `tracks` in
`modules/muziek/muziek.tscn` and name it as `track` in a ruleset.

Then listen. The music room (`Muziekkamer` in the menu, or
`--ruleset=muziekkamer`) plays a track with nothing around it. By hand, the
sliders Voortgang, Druk and Rust are the three numbers (Speelhand is how human
the players are, all the time); otherwise one of
three made-up matches (calm, wrong in the middle, lost) sends the bus events
of a real one, at up to four times the speed, with the clock of its ebbs. It
shows the act (with `eb` behind it in a lull and `opmaat` in a run-up),
phrase, bar, tempo, chord, both axes and which parts of the act play; a click
silences a part. The buttons under Gebeurtenissen send single events (a
tower and amber are only heard in a lull), and the keys play one
instrument of the track, laid round the note it is at home on: a kick is
tried as a kick.

`Partituur` in the head of the room turns the sheet over to the score, which
writes itself while the music plays (Esc turns it back). The bar that began
stands there in thin ink and a quill writes it out as it is heard. It has the
clefs, signatures, beams, dynamics and numerals of a printed score; for who
does not read those, a trail shows how long a note is, a glow what sounds and
the margin who plays. Red notes are stingers: the music answering the game.
As madness rises the lines waver and the ink blots. An instrument that is on
no staff of `%Partituur` is written on the top one, so put a new one in the
`instruments` of a staff.

```sh
godot --headless --path . -- --solo --ruleset=res://tests/oefenkaal.tscn \
  --level=res://tests/oefenbaan.tscn --muziek-zonder-beeld \
  --with=muziek:res://modules/muziek/muziek.tscn \
  --with=opname:res://tests/muziek_opname_module.gd \
  --muziek=zomeravond --muziek-opname=/tmp/zomeravond.wav
```

records a track to a WAV, with beside it a `.json` that says what played in
every bar. `--muziek-plan=0.1:0.2:8,0.5:0.9:8` is the walk it takes: progress,
pressure and bars per step (a fourth number is the rest); without it, every
act calm, half and hard. `--muziek-speelhand=0` records it as it is written. `--muziek-getij=3:22:20` records a told match
instead: three waves, floods of 22 seconds and ebbs of 20 with their clock,
so the cadences, the lulls and the run-ups are in it, and the `.json` says
when each flood began. Its `seconds` (of sound) beside `wall` (of the clock
on the wall) show how far the sound ran behind in a run without a sound card.

The instruments are `klanken/*.tres`. The classical ones play
samples in `klanken/`, cut from the FluidR3 soundfont (MIT, see
`HERKOMST.md` there); the machine's drums are made by the same script (the
ones with a pitch at an E, which `--check` measures), and its basses are the
engine's oscillator. The lute is the soundfont's nylon guitar with two
strings to a course. The heavy guitars are whole power chords of its clean
guitar, played through an amplifier that the script writes out (a chord only
growls when its notes distort together), twice, for left and right; the toms
are each tuned to the note they ring at and played as notes of the chord, so
a fill is in tune. `tools/maak_klanken.slarp` makes the samples again (it needs `fluidsynth` and the
soundfont; `--check` measures their tuning, loops and levels) and
`tools/schrijf_klanken.gd` the instruments from them.

The samples are pressed: 172 of them in 47 banks, `klanken/*.klk`,
0.69 MB instead of 17.5. `maak_klanken.slarp` leaves the masters, ordinary 16-bit
`.wav` files, in `build/klanken/`, outside git, and `tools/pers.slarp` presses
those. `--pers` presses them again without the soundfont; `HERKOMST.md` tells
how to get them out of git. `--zoek` looks again how finely each sample has to
be pressed: until its noise lies as far under what the ear would still catch
(a model of masking after ITU-R BS.1387) as that of Ogg Vorbis at quality 2.
The answer is `fijner` in `klanken.json`, in dB.

The core unpacks them (`slarp/pers/pers.slarp`, `SlarpPress`), and `--check`
measures them with that same code. The orchestra does it when a track starts, for the
instruments of that track, on all cores: 40 to 70 ms on a machine with 20 of
them, 130 ms with four, 300 ms with one. It keeps them until the next track,
which only unpacks what is new. Those of the voices and their gestures it
unpacks beside the game, after the track, and keeps for as long as it is there. A bank that is missing or broken gives a warning
and a silent instrument.

**A sample of your own.** Drop a mono `.wav`, imported with Compress Mode PCM,
in `samples` of an instrument and its note in `roots`. It plays instead of the
bank. For ordinary files of what is in the banks:

```sh
tools/pak_klanken_uit.slarp /tmp/klanken luit harp
```

Whoever changes the format changes `tools/pers.slarp`, `slarp/pers/pers.slarp` and
the VERSION there, and makes the bank in `slarp/pers/pers_test.slarp` again.
The export takes the banks along by `include_filter="*.klk"` in
`export_presets.cfg`: a new preset needs that too.

The conductor's rules are Slarp, in `slarp/muziek/`; see
[The Slarp core](#the-slarp-core). The browser music room compiles the same
sources to WebAssembly.
Each performance owns its own state. The conductor chooses phrases and active
parts, tracks the wave clock and computes note timing and velocity. Godot
reads the track resources, queues notes, draws the score and sends the
host's bar decisions to the guests.
See [tools/muziek](../tools/muziek/README.md) to rebuild it and compare both players.

The engine is barelymusician 0.8.5 (MIT), in `addons/barelymusician/`;
`HERKOMST.md` there says where each file comes from. It was chosen for its
clock: notes land on the sample they were written for, also while the tempo
moves. Only `modules/muziek/orkest.gd` talks to it. The Linux and macOS
libraries include a patch for a crash when Godot closes. To rebuild on a
Mac with the Xcode Command Line Tools and CMake, run
`tools/bouw_barelymusician.slarp macos`. Without the addon the game runs, silent.

### The orchestra talks

A text can be said by an instrument. The core makes syllables of it (see "How a text becomes yapping"); `babbel.gd` plays them,
in the key and on the beat of the music, and the orchestra answers at the ends of sentences while the music gives way.

**In a level**: put a `Prater` (`bouwdoos/prater.gd`) anywhere, or under a model. Give it `lines`, a `voice`, a `mood` (empty: the
words decide) and `when` it speaks: `NADERT` (a kolver comes within `near`), `GERAAKT` (a ball hits it) or `GEROEPEN` (only
`speak()`). Its caption appears as it is said. A `Praatvat` is a barrel with one inside; it has the same `voice` and `mood`.

**From a module**: `ctx.service(&"music")` has

| Call | Does |
| --- | --- |
| `say(text, stem, {"mood", "from", "seed"}) -> Praat` | Says it. `from` is the Node3D it comes from. `Praat` tells how far it is: `heard()` (characters), `mouth()` (0..1), and the signals `syllable`, `gesture`, `ended`. |
| `hush(praat)` | Cuts it short; without an argument everybody. |
| `stems()`, `moods()` | What there is: `id`, `label`, `note`. |

Two talkers sound at once (`at_once`). One more takes the voice of the farthest, or of the oldest when they are as far; the loser
goes on in silence. A talker that says something new interrupts itself. Without sound all of it runs on, silently.

**A voice** (`Stem`) is an instrument in a throat. The core makes its sound, sample by sample
(`slarp/babbel/keel.slarp`): vocal folds and the instrument go through the five resonances of a mouth, and breath
and consonants are noise beside them. A line is made ahead of time on another thread and played by the orchestra.

`reed` is how much the folds do and how much the instrument. At 0 a bassoon says “aa”; raise it when “aa”, “ie” and
“oe” sound alike, as they do on glass or a flute. `mouth` near 0 leaves the instrument bare. `hollow` makes the head
larger (below 1) or smaller. `air` is breath, `push` overdrives the throat. `crowd` puts up to eight of them side by
side, each with a head, a pitch and a moment of its own; `spread` sets them apart. `consonants` is how loud the mouth
makes them, `knock` how loud the drums of the orchestra strike along.

`pitch`, `range` and `speed` set the speaker’s usual pitch, pitch range and pace. Set `melody` near 1 to sing
in key like the `voorzanger`, or `beat` near 1 to rap in time like the `ratelaar`.

**A mood** (`Gemoed`) bends a voice and has the `words` that call it up. `breath` turns the voice into breath: at 1
nobody hears a pitch. `scream` forces it through a tight throat: louder, brighter, and too rough to be polite.
Its `gestures` are stingers (`Steek`) whose `id` is a place in the text: `opent`, `stelt`, `vraagt`, `roept`, `zweeft`,
`rust`, `lacht`, `zucht`. A mood without `words` only comes when a text or a talker names it: `{fluister}`, `{prevel}`,
`{grom}` and `{schreeuw}` are such ones, and so are the moods made for singers: `{duister}` (low and covered), `{voluit}`
(full-chested, no scream) and `{brul}` (a scream with a chest under it). What makes a voice shrill is `scream`: even the 0.3
of `{grom}` puts almost half of the smith’s sound between 2 and 4.5 kHz.

**Another language.** Babbel reads letters as a Dutch reader does. Write `{what the caption shows|what the mouth reads}`
where that goes wrong: `{Stand up and admit|stend up end edmit}`.

**Gibberish.** What stands `~between tildes~` is a language that sounds like the one you wrote, and is none. A consonant
becomes another of its kind, so “sex” still bites and “rebel” still rolls; a vowel moves in the mouth; an end may fall off. The
time, the melody and the mood stay, and the reader still sees the words. `slur` on the voice says how much of it happens: at 0 every
word is as you wrote it, at 1 only the sound of a language is left. The same word always becomes the same nonsense. Voices that
sing a line together should have the same `slur`, or they say different things.

#### Singing a score

In the Muziekkamer, choose **De IJzeren Ring** and **Met de hand**. Set **Rust** to 0%,
**Voortgang** to 80% and **Druk** to 90%, then press **Speel**. Click **III, smid** to mute
the lead. Click again to bring it back on the next bar. The header shows the words.

To write a vocal part, set `Partij.singer` to a `Stem` and give the part a named `line`.
For a two-bar phrase with the line `roep`, set `Zin.lines[&"roep"]` to `"1! 5 | 1 _"`
and `Zin.lyrics[&"roep"]` to `PackedStringArray(["{boos}Dag Jan!", ""])`.
Write one note per syllable. The instrument plays the second bar and covers any bar
where the words do not fit; the log says which. Words that begin with `_` go on with the last
note of the bar before, so a note can be held over the bar line. A text can begin with a mood,
as above. Several parts can sing at once: each has its own mouth, so a character can speak over the music.
Read the current lines from `music.state()["lyrics"]`.

A track in which somebody sings sounds 0.14 seconds behind its clock (`BEHIND_SUNG` in `dirigent.gd`).
A consonant comes before its beat, and that is the room for it.

Two numbers of an act (`Bedrijf`, group Singers) say who is the star. `sung_db` lifts the voices, or below 0 makes them one
more colour of the orchestra. `sung_room_db` says how far the instruments with a tone step back while somebody sings; drums
(a `Klank` that plays its sample once) stay where they are, so a chorus keeps its blow. In the first act of De IJzeren Ring
the voices stand 5 to 10 dB under the band. In the last they stand 0 to 8 under it, and 0 to 5 in the recording of the song.

#### De IJzeren Ring

The track for the last level of a campaign: the whole *Ring*, in the order of the opera, with the
machine of Marilyn Manson’s *This Is the New Shit* in it. `_ijzeren_ring()` in `tools/schrijf_stukken.gd`
is where to change it; the text above it says how the two hang together.

| | Act I, *Rheingold* | Act II, *Walküre*, *Siegfried* | Act III, *Götterdämmerung* |
| --- | --- | --- | --- |
| Key and metre | E♭ major, twelve-eight | B minor, nine-eight | D minor, four |
| In the flood | 11 scenes, 88 bars | 16 scenes, 128 bars | 17 scenes, 128 bars |
| In the lull | 4 scenes | 4 scenes | 4 scenes |
| Who has the tune | the orchestra; the voices only colour it | both | the smith says it once, the orchestra answers |
| Who sings | the nixen without words, Alberich low and dark after them, Donner | the Valkyries, Siegfried at the forge; a whisper that has the beat of “babble” and not yet the word | the smith has the words, the hall shouts back, the nixen return |
| How sharp the voices are | nobody screams: `{duister}`, `{voluit}` | five bars of `{brul}` | `{brul}`, and one `{schreeuw}` before the chorus |

After a lull the opera goes on where it was, so each scene is heard before one comes back.
A scene names a rhythm of `RITMES`, which writes the lines of the drums, the guitars and the bass, and of the bed
under them: `dek` (strings), `zaal` (choir) and `bodem` (basses). What a scene writes itself (`ijzer` is a riff for the
guitars) goes before that. Leave the bed out of a verse: the chorus is only big when what comes before it is not.
`STILTES` names the bars in which a scene holds its breath: the band falls silent, the opera stands alone, and a roll
brings everything back. Keep those away from the first bars of a scene, because a wave begins there.

The song comes in by degrees. Its hook is a music box in the first act. In the second it turns up under more and more
scenes, and the bridge (`schemer`) has it nearly alone: four beats against the opera’s three, first the music box and then
the celli. `onthulling` opens the last act with the Ride over the riff of the chorus, drops everything and has the smith
whisper the first line of the song. Nobody sings a word of it before that. A bridge or an opening with the words in it
makes the change sound like another track.

The words of the song stand between tildes, so they are mostly gibberish. Only “new shit” is not: it is what the babble has been
working toward, and it comes out clean. Wagner’s own words (“Nothung!”) stay what they are. At the `slur` of 0.4 that every voice has, a speech
recogniser finds about one word in six of the smith’s lines sung alone; without it, one in two. Turn `slur` down on `smid.tres`
and `mannen.tres` for more of the song, up for less.

The Ride of the Valkyries holds the acts together. A scene that has it writes it twice, as `zang` and as `rit`: the second
line is for brass and strings of its own (the parts `rit, …`). It opens the second act, comes back after the fire and at the
end with the hook in its gaps (`rit_ijzer`), calls every wave from the second act on (`oploop`, `oproep`) and carries the
last act (`onthulling`, `refrein`, `refrein_koper`, `couplet_vol`). Together with the rest of the orchestra it stands 3 to 4 dB
under the machine in the second act.

The last act does not sing the whole song. Each line of it is heard, and then the brass gets the bars that are left: the
curse and the spear in the verse, the Valkyries in the chorus. `refrein_koper` is the chorus as the orchestra has it. The
orchestra stands about 5 dB under the machine there; at 8 dB under it, what is left is a cover of the song.

The track turns the engine’s compressor off (`comp_mix`), which made a verse as loud as a chorus. When you add a scene,
record it (`tests/muziek_opname_module.gd`) and look at the peaks: they should stay just under the ceiling of the limiter.

The notes of the opera come from the piano score in the
[Wagner Ring Dataset](https://zenodo.org/records/7672157) by Weiß, Arifi-Müller, Krause, Zalkow, Klauk, Kleinertz and
Müller (CC BY 3.0), moved to the key of the act and thinned out.

#### How a voice was measured

The mouth was set against the voice in a recording of the song: stripped from the band, one line at a time, with the same
notes and words sung by Babbel beside it. What was compared, the recording first:

| Line | Tone over noise (dB) | 1–2 kHz | 2–4 kHz | 4–8 kHz |
| --- | --- | --- | --- | --- |
| Muttered (“Babble, babble”) | 0 / 1 | −8 / −5 | −8 / −7 | −10 / −12 |
| Whispered (“Everything has been said”) | 0.5 / −0.4 | −7 / −10 | −8 / −12 | −3 / −6 |
| Screamed (“This is the new shit”) | −0.5 / 1 | 0 / −4 | 3 / 5 | −5 / −3 |
| Growled (“Now it’s you know who”) | −0.2 / 2 | −5 / −4 | −8 / −10 | −10 / −15 |

The bands are in dB against what lies below them. Before this a line had 10 to 16 dB more tone than noise and next to
nothing above 4 kHz. That is the difference between an organ pipe and somebody who is angry.

#### Recording a voice

`tests/babbel_opname_module.gd` records lines to a `.wav`, with every syllable in a `.json` beside it, to listen and to measure:

```sh
godot --headless --path . -- --solo --ruleset=res://tests/oefenkaal.tscn \
  --level=res://tests/oefenbaan.tscn --muziek-zonder-beeld \
  --with=muziek:res://modules/muziek/muziek.tscn \
  --with=opname:res://tests/babbel_opname_module.gd \
  --babbel-opname=/tmp/stemmen.wav --babbel-lijst=stemmen
```

#### How a text becomes yapping

`slarp/babbel/` decides what one hears of a text: which syllables, when, how high and how loud, and where the orchestra may
comment. It knows no instrument. `SlarpBabble` takes a voice, moods, the beat and the chord of the moment, and gives rows:
a syllable is a glide over three pitches with a mouth that opens and closes.

| File | Decides |
| --- | --- |
| `letters.slarp` | UTF-8, and which letter or sign a character is |
| `woord.slarp` | Syllables, vowels, stress. Dutch first: `known-stress` lists the words the rules get wrong |
| `tekst.slarp` | Sentences and phrases, tags, \*stars\*, ~tildes~, brackets, quotes, lists |
| `wartaal.slarp` | Gibberish: which sounds and vowels take the place of those that were written |
| `spreker.slarp` | The voice and the moods, and which mood a sentence has |
| `maat.slarp` | Time: stresses, breath, the beat |
| `wijs.slarp` | Melody: accents, six shapes of a sentence, its end, the tune of the voice, the tones of the music |

Does it stress a word wrongly, then add the word and the number of its syllable (from 0) to `known-stress`, and a line to
`woord_test.slarp`. `babbel_test.slarp` says what one must hear: a question ends high, a list climbs, a sad line is not slow anger.

The `words` of a mood are its cues: a word, a few words, a beginning (`schurk*`), a word with its sign (`brand!`), or a sign
alone (`!` `!!` `?` `?!` `...`, and `haha` for whoever laughs). One after "niet" or "geen" does not count. Choose words that
mean one thing: "weg" is also a road, so the angry one has `ga weg`.
The first mood is the ordinary one. A text can also name a mood: `{boos}Wat moet dat?{} Nou goed.`

#### The workbench

**Try a voice.** Open **Muziekkamer → Babbel** and choose **Klankproef**. Switch between
**Het vat** (bassoon) and **De buurvrouw** (oboe) to hear the same vowels on both instruments.
Try **De notulist** (harpsichord) and listen for the pluck in “sa”. Choose **Omslag** to hear one
voice change mood. A tag like `{boos}` overrides the selected mood until `{}` restores it.
With **Automatisch**, words and punctuation set the mood of each sentence.

Type your own line and press **Zeg** or Ctrl+Enter (Cmd+Enter also works on Mac). **Zwijg** stops
the voice. Choosing a voice or mood replays the line immediately. An example replaces your text.
Undo restores it. To add examples, edit `lines` in `babbelblad.tscn` using `Babbelzin` resources.

With **Met z'n tweeën**, the speakers alternate on nonempty lines. Select **1.** or **2.** to set
that speaker’s voice and mood. **Muziek** selects the same backing track as the main sheet.
Leaving Babbel stops the voices and keeps the track playing. Without audio, the pen still follows
the speech. Without the `muziek` module, the Babbel button is disabled.

The pen (`babbelpapier.gd`, a line of it `babbelregel.gd`) writes down what the
service tells through `Praat`. Each line has, from top to bottom: the gestures
of the orchestra as red notes, and the name of a mood that begins there; the
melody, a stroke for each syllable, heavier with stress, trembling where the
voice does; the consonants and the vowels; and the text, dark as far as it is
heard. The consonants are a thick tick for p t k, a thin one for b d, hatching
for s z f v, a zigzag for g ch, an arch for m n ng, a slant for l r w j and three
dots for h. A vowel is a round as open and as wide as the mouth. The thick
rule is the middle of the first thing that voice said, the thin ones lie a fifth
above and below, so two moods of one voice can be laid under each other. Time
runs to the right (`second_wide`), but never faster than the letters have
room. The sheet keeps `most_lines` lines. Sizes and inks are exported on the
node `Papier`.

## Layout

```
core/        the kernel: small, and meant to stay small
  boot.gd      entry point: arguments, menu, session, match
  match.gd     root script of a ruleset scene; runs the modules' lifecycle
  module.gd    base class of every module
  context.gd   what a module is handed: net, bus, services
  bus.gd       local events between modules
  kern.gd      the door to the core in slarp/
  beurten.gd   how often a player may do a thing that has to rest
  natuur.gd    the physics of a match, ctx.physics
  loper.gd     what stands on legs in it
  net/         session, named events, state streams, replicated sets,
			   host-simulated bodies mirrored on clients
  shell/       the menu, its theme and the view behind it
addons/slarp/  the library built from slarp/, and Jolt Physics
addons/toverlantaarn/  the library and shaders of the renderer
addons/godotsteam/  the bridge to Steam, with its binaries
addons/barelymusician/  the engine the music plays on, with its binaries
bouwdoos/    the building kit: pieces and markers for levels
levels/      sounds and pictures of the korpshuis; the scenes that the levels came from
art/         Crocotile sources, numbered revisions
slarp/       the core, rules written in Slarp, a folder per part; kern.md
			 has the table. And toverlantaarn/, the renderer
docs/        this manual, the art direction, the rules, the world, ideas
wereld/      the levels, prefabs, tracks and notes that the editor changes
modellen/    models the game loads, made from art/ by tools/
veldtochten/ campaigns: a story, its chapters and the hub
sfeer/       the look: the hours (sky, sun, mist, grade, lens), the
			 material of the models, the palette, props that give light;
			 papier/ is the look of all text
modules/     gameplay: every folder can be deleted or replaced
  arena/       opens the level on every peer
  kolvers/     player bodies and movement; figuren/ are the dolls that move
  ballen/      balls
  kegels/      skittles
  slag/        the stroke, and the path a ball will take while winding up
  knal/        the blast
  hud/         debug overlay (F3)
  waarden/     bonuses by name, per player and for the team ("mods")
  ambachten/   the six classes
  aanvoer/     the supply: veins, balls of iron, peat and amber, feeding
  agenda/      the lesson of the first level
  bestorming/  an attack: nests, what they send, the heart
  aanwas/      experience, levels, the growth web and the guild's tree
  hoeden/      the silly hats players are told apart by, and their faces
  schatkist/   the team's purse and the coins on the road
  geesten/     the spirits: kinds, walking the road, being hit
  golven/      the waves of a defence, winning and losing; regie.gd is what
			   both directors do
  kunsten/     the arts of the kolver: pole vault, riding a ball, and more
  parcours/    the race to the bell in the korpshuis
  proef/       the meters and boards of the test range
  streken/     the tricks of the spirits
  torens/      towers: placing, building, shooting, selling
  bouwsels/    pieces to build out with: decks, ramps, ziplines, launchers, stairs, ladders
  bouwmenu/    choosing what to build: the groups and the build wheel
  effecten/    what you see and hear when something happens
  muziek/      the music, written while it plays, and the orchestra that
			   talks; stukken/ are the tracks, klanken/ the instruments and
			   their samples, stemmen/ the voices, gemoederen/ the moods
  muziekkamer/ the music room: a sheet to play with the music, off the menu
  scherm/      the screens
  veldtocht/   the campaign: chapters, the countdown, progress, the story
rulesets/    what can be played: each names a file of wereld/
tests/       modules that test and inspect, added with --with
tools/       publishing models, pictures and sounds; checking the look;
			 writing tracks and instruments, building the music engine
```

## The installers

```sh
tools/maak_installer.slarp            # all of them; the one for macOS only on a Mac
tools/maak_installer.slarp windows    # build/Colvekerels-VERSION-setup.exe
tools/maak_installer.slarp arch       # build/colvekerels-VERSION-1-x86_64.pkg.tar.zst
tools/maak_installer.slarp macos      # build/Colvekerels-VERSION.dmg
```

One command, from a clean clone. It needs `curl`, `unzip` and docker (for
Windows alone, `makensis` 3 does too). The one for macOS needs a Mac instead of
docker, as only a Mac can sign and pack.

- **Version**: `slarp/gastheer/versie.slarp`. The game, the setup program, the
  package and the file names all take it from there; raise it for a release.
- **What goes in**: `tools/bouw_spel.slarp SYSTEM` makes the folder with the
  game, for any system on any of them, and that is what you give away. `contents`
  in that script lists the folders with content and `is-content` the kinds of
  file that go with it.
- **Licences**: `licences` in the same script lists whose work is in the game.
  Add a line for a new font, sound or library.
- **The icon** is `icon.svg`. `tools/maak_iconen.slarp` draws it in the shapes of
  each system, in `tools/installer/iconen/`; run it when the icon changes.

### Windows

The setup program speaks Dutch, or English on an English Windows. It installs
for one user without administrator rights, puts a shortcut in the Start menu
(and on the desktop when asked) and an entry in Apps, and replaces an older
version. Uninstalling keeps the player's progress, hat, settings and worlds
(`%APPDATA%\Colvekerels`) unless they tick the box to erase them. Silent:
`setup.exe /S`, and `Verwijderen.exe /S`.

`tools/exe.slarp` gives the program its icon and its name, and says that it has
windows of its own: Windows then opens no black one for text beside it. When the
game cannot start it says why in a message of the system.

- **Not signed**: Windows SmartScreen warns about an unknown publisher; choose
  "More info", then "Run anyway".
- **Hosting**: the setup program does not touch the firewall. A host needs UDP
  port 24565 open. Windows asks the first time you open a session: allow it
  for private networks. To play over the internet, forward that port in the
  router. Who only joins needs none of this, and a Steam game needs none of it.
- **Tried under wine only**, not on a real Windows.

### Arch Linux

```sh
sudo pacman -U colvekerels-VERSION-1-x86_64.pkg.tar.zst
```

The game is then in the menu, and `colvekerels` starts it; `sudo pacman -R
colvekerels` takes it away. Progress, hat, settings and worlds are in
`~/.local/share/Colvekerels`, the same place as when the game runs from source,
and stay. The recipe is `tools/installer/arch/PKGBUILD`. The package is not
signed, and a host opens UDP port 24565 in the firewall by hand.

### macOS

A disk image: open it and drag the game to Applications. It takes macOS 15 and a
chip that traces rays, an M3 or newer. Progress, hat, settings and worlds are in
`~/Library/Application Support/Colvekerels`, the same place as when the game runs
from source. A newer version replaces the app and leaves them alone.

- **Signed without a certificate** (ad hoc), because an Apple chip runs nothing
  unsigned. macOS does not know who made it, so it stops the game the first
  time. The player opens System Settings, Privacy & Security, and chooses "Open
  Anyway"; `tools/installer/macos/Lees mij.txt` on the image says so. Only a
  paid Apple developer account takes that step away.
- **Never run on a Mac yet**: the game for macOS builds on every system, but
  nobody has started it, and the window (`slarp/toverlantaarn/metal.slarp`,
  "the window") is new.
- **In the app** the program is `Contents/MacOS/Colvekerels`, and everything else,
  the libraries too, lies in `Contents/Resources`, where
  `slarp/gastheer/thuis.slarp` lets it look.

### Players of version 0.5.1 and before

Those kept what they remember in a folder of Godot. The game copies that to its
own folder the first time that it starts, and notes that in `overgenomen.txt`
there. The old folder stays as it was.

## The seam

The game will change shape many times before it is good. Four rules keep that
cheap:

1. **A module never references another module's code or nodes.** It talks
   through `ctx.bus` (events) and `ctx.service(name)` (lookups by name, called
   duck-typed). A missing service is normal and must be handled.
2. **A module never declares an RPC.** It registers named events, streams and
   sets on `ctx.net`. Only `core/net/net.gd` touches the multiplayer API.
3. **Numbers are exported properties**, not constants, so they show in the
   inspector and a ruleset can override them.
4. **Replacing a module never needs a kernel change.** If it seems to, the
   kernel is missing a general tool; add that instead.

To replace a system, make a new module scene that provides the same service
name and swap it into the `rules` of a level. To try a variant next to the original,
duplicate `thuis/proefbaan` in the editor, change what differs, and press Play. To add a system to a
running ruleset without editing it, use `--with=NAME:res://path/to/module.gd`
(or `.tscn`).

### What a module can use

A module is a scene whose root extends `core/module.gd`.

```gdscript
extends "res://core/module.gd"

@export var speed := 7.0           # tuning: shows in the inspector

func _module_setup() -> void:      # register: events, streams, sets, services
func _module_start() -> void:      # every module is set up; begin
func _module_teardown() -> void:   # the match ends

ctx.bus.on(&"world.blast", handler)            # local events
ctx.bus.emit(&"stroke.struck", {...})
ctx.provide(&"balls", self)                    # offer a service
ctx.service(&"balls")                          # use one; may be null
ctx.markers(&"pad")                            # the nodes of a group in the level
ctx.feet(peer)                                 # where this player stands, or null
ctx.everybody()                                # everyone, as rows for the core: peer, x, y, z
ctx.coins(); ctx.pay(cost)                     # the purse; pay is false when there is too little
ctx.earn(amount, reason, at)                   # the host puts something in it
ctx.unlocked("windmolen")                      # may the team use it
ctx.bonus(peer, &"loop.sprong")                # what someone's bonuses add up to
ctx.grant(peer, &"ambacht", {"loop.sprong": 0.2})  # the host gives them

ctx.travel("stroe")                            # the host takes everyone to another ruleset
ctx.leave()                                    # this peer goes back to the start menu
ctx.session                                    # what outlives a match, on this peer

ctx.net.is_host()
ctx.net.on_event(&"slag:strike", handler)      # handler(sender_id, data)
ctx.net.send_to_host(&"slag:strike", data)     # any peer asks the host
ctx.net.on_host_event(&"slag:struck", handler) # only the host tells this: a client who sends it is not heard
ctx.net.broadcast(&"slag:struck", data)        # the host tells everyone
ctx.net.on_joined(handler)                     # the host: handler(peer) for who has loaded the match
ctx.net.on_left(handler)                       # and for who leaves it
ctx.net.stream_down(name, hz, encode, decode)  # host to clients, unreliable
ctx.net.stream_up(name, hz, encode, decode)    # client to host, unreliable
ctx.net.create_set(name, on_spawn, on_despawn) # host-owned things on all peers
```

`core/net/synced_bodies.gd` wraps a set and a stream for the common case of
things that fall and roll, which the host simulates and clients see: give it one
factory that instantiates a scene. Its root is a RigidBody3D, whose mass, shapes
and damping count; every peer only moves it.

### The physics

Godot's own physics is off in the game (`3d/physics_engine` in `project.godot` is
`Dummy`) and on in the editor, where it finds what you click. So in the game a
RayCast3D, an Area3D and `direct_space_state` find nothing, and a RigidBody3D does
not fall by itself. `ctx.physics` (`core/natuur.gd`) does this work:

```gdscript
ctx.physics.ray(from, to)                      # {position, normal, collider}, or {}
ctx.physics.rays(ways, layers)                 # many at once, as rows of numbers
ctx.physics.sweep(radius, from, motion)        # how far a ball can go: 0 to 1
ctx.physics.overlaps(shape, at, layers)        # the nodes this shape would be in
ctx.physics.flight(from, velocity, radius, damp, far, seconds)  # the path of a ball
```

`Layers.WORLD` is what is solid, `Layers.KOLVER` the kolver of this peer. Bodies that
come and go are followed. After you move a solid body or switch its shape, call
`Kit.switch(shape, on)` (`bouwdoos/kit.gd`), or the core does not know.

`ctx.travel(ruleset)` ends the match and starts one with another ruleset (a
name from `rulesets/` or a path) for the whole session. Only the host can; it
returns false when it cannot (a client, no such scene, or a journey already
begun). The connections stay and every module is made anew. What must outlive
the match goes in `ctx.session`, a Dictionary that lasts until the session is
left. Each peer has its own and nothing in it is sent, so send what others must
know. Use one key per module (`ctx.session["ambachten"]`), and keep plain values
in it: nodes and resources of a match are gone after it.

Modules set up and start in the order they have in the ruleset scene.

### Contracts of the modules that every match has

| Service | Provided by | Offers |
| --- | --- | --- |
| `arena` | arena | `spawn_point(index)`, `markers(group)`, `open(path)` |
| `kolvers` | kolvers | `local_kolver()`, `position_of(peer)`, `eye_of(peer)`, `local_aim()`, `launch_local(change, cancel_fall)`, `carry_local(carrier)`, `release_local(carrier)`, `carried_local()`, `on_bog_local()`, `set_local_brain(brain)`, `kolver_count()`, `peer_ids()`, `set_look(peer, scene)`, `set_traits(peer, traits)` (level, face, hat: what a doll shows), `mirror_local(on)` (the local figure faces its own camera), `gesture(peer, name)`, `send_mind(mind)`, `call_mind_back(mind)`, `mind_away()`, `mind_board()`, `set_local_zoom(times)`, `local_zoom()` |
| `balls` | ballen | `spawn_ball(pos, vel, kind, spin)`, `strike_ball(id, vel, spin)`, `nearest_ball(pos, radius)`, `ball_position(id)`, `ball_velocity(id)`, `ball_mass(id)`, `remove_ball(id)`, `ball_ids()`, `ball_count()`, `deflect_ball(id, velocity)` (a spirit turns it; the stroke goes on), `ball_in_play(id)`, `ball_flown(id)` and `ball_rolled(id)` (metres since the stroke), `ball_speed(id)` (m/s, as this peer saw it), `set_heat(id, heat)`, `ball_heat(id)`. A struck ball is live until it first touches something solid. |
| `pins` | kegels | `pin_count()`, `standing_count()`, `request_reset()` |
| `stroke` | slag | `kinds()`, `kind_ids()`, `current_kind()`, `current_label()`, `select(id)`, `cooldown()`, `charge()`, `cancel()`, `request_strike(kind, power)` (false while it recovers), `predict(kind, power)`, `boost(ball)` (on the host: what the stroke makes of that ball's hit now) |
| `blast` | knal | `request_blast()`, `charges()` |

Any service may offer `debug_text()`; the HUD shows what it finds.

| Bus event | Emitted by | Data |
| --- | --- | --- |
| `arena.loaded` | arena, on every peer | `path` |
| `kolver.spawned` | kolvers | `peer`, `local` |
| `stroke.struck` | slag, on every peer | `peer`, `ball`, `kind`, `power` |
| `stroke.windup` | slag, for the local player | `peer`, `charge` |
| `stroke.swung` | slag, for the local player, before the host answers | `peer`, `kind`, `power` |
| `stroke.denied` | slag, for the local player who strikes too soon | `peer`, `left` (seconds) |
| `stroke.selected` | slag, for the local player | `peer`, `kind` |
| `world.blast` | knal, on every peer | `pos`, `radius`, `speed`, `by` |
| `ball.landed` | ballen, on the host, once per stroke | `ball`, `pos`, `vel` (just before the touch), `mass` |

| Level group | Added by | A module may call |
| --- | --- | --- |
| `startplek` | `Startplek` | `global_position` |
| `kegelveld` | `Kegelveld` | `positions()` |
| `drassig` | `Veld` with `boggy` on | nothing for the ground: it is the body a kolver stands on. `stir(points)`: where kolvers wade this frame, so its mist reacts; the kolvers module calls it every frame on a peer with a window |
| `vaste_grond` | `Plein`, `Straat` | `covers(point, margin)`: true where it makes the ground firm |
| `aanleg` | `Aanleg`, `Plein` | `sockets()`: spots in the world where a piece's foot fits, `[{kind: "top", fits: ["voet"], xf, twists, base}]`; read when a level loads |
| `aansluiting` | every socket node (`aansluiting.gd`) in the tree: under a piece, a tower, a house or any level node | its `kind`, `fits`, `twists`, `width` and `global_transform`; its parent is the owner. `Aansluiting.revision` changes when one enters or leaves the tree. A ghost has none. |

### Contracts in a match

The chapters add these; [spelontwerp.md](spelontwerp.md) has the ones of the
supply, the attack, the agenda, the arts and the race. The header of each module's script is the full
contract: its service, bus events, net names and the bonuses it reads.

| Service | Provided by | Offers, in short |
| --- | --- | --- |
| `mods` | waarden | `total(owner, key)`, `set_source(owner, source, values)`; owner 0 is the team |
| `classes` | ambachten | `kinds()`, `class_of(peer)`, `request_class(kind)`, `can_change()` |
| `progress` | aanwas | `level(peer)`, `points(peer)`, `web_nodes(peer)`, `request_web_node(id)`, `team_nodes()`, `request_team_node(id)`, `unlocked(id)` (a tower or building piece) |
| `hats` | hoeden | `kinds()` (each with who wears it), `hat_of(peer)`, `face_of(peer)`, `request_hat(id)`, `request_face(face)` |
| `treasury` | schatkist | `coins()`, `add(amount)`, `spend(amount)`, `drop(pos, amount)`, `pickups()` |
| `mobs` | geesten | `spawn(kind, lane, hp_scale)`, `ids()`, `position_of(id)`, `progress_of(id)`, `in_range(center, radius)`, `damage(...)`, `push(...)`, `pull(center, radius, metres, by)`, `slow(...)` |
| `waves` | golven or bestorming | `phase()`, `wave()`, `preview()`, `lives()`, `lives_max()`, `targets()`, `request_next()`, `request_restart()` |
| `towers` | torens | `kinds()`, `can_place(kind, pos, yaw)`, `snap(kind, aim)`, `request_build(kind, pos, yaw)`, `request_sell(id)`, `info(id)` |
| `structures` | bouwsels | `kinds()`, `select(kind)`, `snap(kind, aim)` (with the `rek` a stretched piece gets), `begin(kind, aim)` and `draw(kind, from, aim, lift)` (a drawn kind: where it begins, and drawn out from there), `placing()` (what the ghost shows now), `hand_keys()`, `join(own, aim)`, `can_place(kind, xf, xf2, rek)`, `request_build(kind, xf, xf2, rek)`, `request_remove(id)`, `info(id)`, `line(id)`, `riding()`, `hint()` |
| `ascent` | uittreding | `state()`, `throw_bolt(dir)` |
| `planes` | vlieger | `state()`, `wait(tower)`, `sling(tower)`, `steer(yaw, pitch)`, `shoot()` |
| `campaign` | veldtocht | `in_hub()`, `current()`, `chapters()` (each with its state, that in words and the best result), `story()`, `countdown()` (`{}` when nobody is leaving), `run()`, `request_run()`, `request_start(chapter)`, `request_return()`, `difficulties()`, `request_difficulty(id)`, `hardness()`, `request_cancel()` |
| `music` | muziek | `available()`, `track_list()`, `play(id)`, `stop()`, `finish(won)`, `sting(id)`, `state()` (act, phrase, bar, beat, tempo, chord, both axes, the rest, whether it is a lull or a run-up, the parts), `set_manual(on)`, `set_progress(0..1)`, `set_pressure(0..1)`, `set_rest(0..1)`, `instruments()`, `audition(id, midi)`, `mute_part(index, muted)`, and for drawing the music `set_score(on)`, `score()` (the notes of the bar that plays), `heard()` (bars since the start). For talk, see "The orchestra talks": `say(text, stem, options)`, `hush(praat)`, `stems()`, `moods()` |
| `buildmenu` | bouwmenu | `groups()` (each with its kinds, their keys, price and lock), `state()` (build wheel open, the group it opens on, what is pointed at, what letting go does), `pick(id)` (`""` puts away), `pick_slot(slot)` (only while it is open), `selected()`, `wheel_open()`, `open_wheel()`, `steer(delta)`, `close_wheel()`, `release_wheel()`, `wheel_key()`, `key_of(id)` |

The modules meet on the bus: `mob.spawned`, `mob.hit`,
`mob.struck` (a ball hit it: which stroke, how far flown and rolled), `mob.died`,
`mob.leaked`, `mob.pushed`, `mob.impact`, `waves.phase`, `waves.cleared`, `waves.lost`,
`match.reset`, `tower.built`, `tower.ready`, `tower.fired`, `tower.sold`,
`tower.shoved`, `kolver.pushed`, `mind.left`, `mind.back`, `plane.launched`, `plane.crashed`,
`plane.out`, `plane.ready`, `structure.built`, `structure.removed`, `structure.grabbed`, `structure.released`, `structure.launched`, `treasury.changed`, `treasury.picked`, `class.changed`, `hat.changed`, `progress.levelup`,
`progress.unlocked`, `mods.changed`, `buildmenu.opened`, `buildmenu.closed`,
`campaign.story`, `campaign.countdown`, `campaign.changed`,
`campaign.denied`, `music.bar` (at every bar line, with the state of the
music) and `music.act` (an act begins), for anything that wants to move with
the music. Effecten, muziek and scherm only listen to the match; take any of
them out and the game still plays.

A bonus is a named number in `mods`, such as `slag.schade`, `slag.herstel`
(how much sooner a stroke is ready), `bouw.korting`,
`loop.snelheid` or `toren.pijltoren.tempo`. Classes, web nodes and guild
nodes grant them; the module that owns the thing reads them. Bouwsels reads
`bouwsel.korting`, `bouwsel.bereik`, `tokkel.haak`, `tokkel.snelheid` and
`springplank.kracht`. A new upgrade is
a new entry in a list, not new code, as long as its key is one a module reads.

Level groups: `pad` (`Pad`), `have` (`Have`), `bouwverbod`
(`Bouwverbod`), `aanleg` (`Aanleg`, `Plein`), `gildetafel` (`Gildetafel`,
`covers(point)`: scherm opens the book there). Towers keep off
every `pad` at any height; pieces may cross one from the bouwsels module's
`road_clearance` up (`runs_near(point, radius)` gives them the road's middle).
Towers keep out of every `bouwverbod`; pieces only out of one
with `forbids_pieces` on. The campaign adds `tochtpoort` (`Tochtpoort`:
`crossed(from, to)`, `covers(point)`, `show_sign(title, line, state)`) and
`kroniek` (`Kroniek`: `show_story(title, text)`). Pieces may start on the spots of an `aanleg`, and
join any socket node in the tree: the sides of a tower, the door of a house. A
tower being placed joins a free edge of a deck the same way. A piece that may
stretch (the vlonder) placed between two things that almost fit stretches a
little to join both; it carries a `rek` in the set, which the host checks
against the kind's limits, and it may touch what it joins. Its model is cut to
that measure, not pulled (`maatwerk.gd`): planks keep their width and their
paint, posts their thickness. A drawn kind (the glijbaan) carries a `rek` too,
for its length, the height of its far end and its bend: `turn` in a `rek`
turns the face at the far end, so a piece that heads off lies flush at both
ends (`warp` in `slarp/bouwsels/maatwerk.slarp`: its sockets, its hull and its model take the same
shape, the model sawn askew), and the host holds it to `bent-within?` there.

The two build modes, towers and pieces, leave each other on the bus: picking
one sends `towers.mode` or `structures.mode` with a kind, and the other steps
out. Neither has keys for choosing a kind: the bouwmenu module reads both
lists of kinds, sorts them into its groups by `category` and calls `select`.
A kind whose category no group has is listed under the rest group, with a
warning in the log. Without bouwmenu nothing can be chosen by hand; without
towers or structures the build wheel shows what is left.

**A mind that leaves.** `kolvers.send_mind(mind)` takes the camera and the hands of
the local player away from the kolver and gives them to any object with `gaze()`
(where the view is) and `look(turn)` (what the mouse turned). The body kneels and
stays where it is until `call_mind_back`, a daze or a new match. What the screen
shows of it, a title, shots, time and keys, comes from `board()` of the mind;
`modules/scherm/geestblad.tscn` draws it for any mind. Uittreding and the Vlieger
both use it, and a next one (a spyglass, a gun on rails) needs nothing else.

`world.blast` shows the pattern for anything that touches several systems:
knal owns no bodies. It announces the blast, and each module moves what it has
authority over: kolvers launches the local kolver, ballen pushes the balls.

## The Slarp core

The rules of the game move to Slarp, one system at a time. [kern.md](kern.md) has
the principles: what belongs in the core, how it talks to Godot and what a new
feature may touch. It also has [the table](kern.md#what-is-in-it) of all parts.

- Most folders in `slarp/` hold the rules of the module or modules of that name.
  They take and give numbers and use nothing of Godot, so they also compile to
  WebAssembly.
- `deur.slarp` in such a folder is the exception: the class and the methods that
  GDScript can call, such as `SlarpMobs` and `SlarpLand`.
- `slarp/natuur/` is the physics and `slarp/ballen/` the balls in it. They call
  Jolt Physics, a library in C++ of its own.
- `slarp/basis.slarp` has the vectors, lists and rows of numbers that they share.
- `slarp/godot/brug.slarp` is the bridge: a GDExtension written in Slarp. Its
  head lists the types that a method can take and give.
- `slarp/spel.slarp` is the root of the library: a line for each part.
- `core/kern.gd` is the other side of the door: it makes such a class and fills
  its rows of numbers.

A module still owns its system. `modules/geesten/geesten.gd` has the exported
numbers, the service, the bus, the network and the bodies. It gives the core its
numbers, the roads and the positions of the balls, calls `step` once a tick and
passes the events on. Other modules only see the service "mobs".

To add a number to tune, export it in the script and add the same name to its
`defrow` in `slarp/`, and a value at that place in the `*_test.slarp`. A script that
has such numbers asks the core for their names (`rule_names()`). To add an event,
number it at `tell!` in the core and add it at the same place in `Event` in the
module.

The numbers of a trick are exports of its child in `modules/streken/streken.tscn`;
its rule is the file of the same name in `slarp/streken/`. For a new trick, write
that file, add its include and name in `streken.slarp`, and give it a script and a
child with its numbers.

A new reason why a piece may not stand gets a number in
`slarp/bouwsels/plaats.slarp`, and its Dutch text at the same place in `REASONS` of
`modules/bouwsels/bouwsels.gd`. A new export of a kind of piece that a rule needs
goes in the row `Make`.

A `Kiempunt` or a `Korpsklok` only holds numbers. Who passes it is judged in
`slarp/parcours/`; the module reads the markers every tick, so you can move them
while the game runs.

After a change in `slarp/`:

```sh
tools/bouw_slarp.slarp --toets   # only the *_test.slarp: a fraction of a second
tests/alles.slarp golven         # builds the core if it changed, then this test
tests/alles.slarp                # the same, then every test that the change can break
tools/bouw_slarp.slarp           # only the build
```

The build makes the libraries for macOS, Linux (x86-64 and ARM64) and Windows
x86-64 in `addons/slarp/bin/`. Commit them with the sources, so that nobody needs
Slarp to play or to work in the editor. Restart the editor to see a new build. It
runs on a Mac with Apple silicon and on Linux, and both make the same libraries. The
first run fetches the compiler at the commit named in
`tools/slarp` and builds it in `build/`. After you change that commit, run
all tests.

Jolt Physics lies beside them (`libjoltc.*`, `joltc.dll`), for the same systems.
`tools/bouw_jolt.slarp` builds it at the version that this Slarp knows; it stops when
the two differ. That is only needed after another Slarp commit.

## The lantern

The *toverlantaarn* (magic lantern) is our own renderer: a ray tracer in compute shaders. It
draws the 3D world of a match in place of Godot when the setting *Toverlantaarn* is chosen
(the button Beeld, or `--beeld=lantaarn` after `--`). Godot keeps the editor, the window, the
HUD and everything else. It is made for this game only: it knows our materials, our hours and
our fog, and nothing more general.

On Linux and Windows it needs a GPU with Vulkan 1.3, and a Godot that draws with Vulkan, as it
does on both here. Hardware for ray tracing makes it faster, but it does without: see
[Without hardware for rays](#without-hardware-for-rays). On a Mac it does need that hardware:
an M3 or newer with macOS 15 or newer, and a Godot that draws with Metal, as it does there.
Elsewhere the setting falls back to Godot's own renderer, and the log says why
(`[toverlantaarn] off: ...`).

With Vulkan the lantern and Godot each have their own device on the same GPU, and share the
memory of one texture: the final image. It is exported as a file descriptor on Linux and as a
handle on Windows; `Gpu.external-memory-type` says which. Godot copies it into a texture of its
own every frame. On Windows Godot does not enable the device extension that this needs. Drivers
may still allow it, so the first time the shell reads the texture back, compares it with what
the lantern rendered, and turns the lantern off when that differs.

With Metal they have the same device, and Godot uses the texture itself. The lantern submits
its command buffers to Godot's own queue, so the GPU keeps the two in order and the CPU never
waits for a frame.

- **Tried on Windows under wine only**, and on NVIDIA only. On Windows the log is
  `%APPDATA%\Godot\app_userdata\Colvekerels\logs\godot.log`.
- **A program without a window hangs in wine 11** at its first call to Vulkan, before any
  of our code. So `replay.slarp` built with `--target windows-x64` needs a call to
  `GetDesktopWindow` in front to run there.

### On a slow GPU

`slarp/toverlantaarn/budget.slarp` keeps a slow GPU up to speed. The Beeldstand
(`sfeer/beeld/lantaarn.tres`) says how many GPU milliseconds a frame may take: `most_time`. When
it takes more, three things happen, in this order:

1. The lantern economises: it traces fewer rays in a frame, and leans more on earlier frames. That takes
   a tenth to a fifth off, and hardly shows. The shaders know it as `F.economy`.
2. It renders the world in fewer lines, down to `least_lines`. `taa` accumulates the frames at
   the resolution of the window (temporal upscaling), so it stays sharp for long.
3. It goes below `least_lines`, down to 360, but only when a frame would otherwise take more than
   `worst_time`. That is 24 ms, for 40 frames per second.

When there is time left it goes back up the same way. A change in lines resets the history of
the shadows, reflections and indirect light, but not that of the image or the fog, so it hardly shows.

A GPU with little to do lowers its clock, and then the same frame takes it up to four times as long. So
a long time only counts when the GPU is at work for at least half of the frame. Keep that in
mind when you measure in the game: at 25 frames per second an RTX 4070 seems to need 18 ms
for what takes it 4.

What economising means, in the order of the passes:

| | In full | To economise |
| --- | --- | --- |
| Points of the irradiance cache | settled ones once in 4 frames, 2 rays | once in 8 frames, 1 ray |
| Shadow rays for the point lights | 2 for every pixel | 1 |
| Shadow and contact rays | in every pixel | blocks of 8 by 4 pixels take turns |
| Rays of a screen probe | 64 | 32, the other half in the next frame |
| Froxels of the fog | all | a quarter |

The blocks take turns in the order of the Thue-Morse sequence (`has_turn` in
`shaders/common.glsl`). Every other frame would not do: the subpixel jitter of `taa` also goes
by the number of the frame, so a pixel would only ever sample one half of itself. A pixel
without a history always gets its ray.

### Without hardware for rays

On a GPU without Vulkan ray query, such as a GTX 1060 or 1650, the shaders trace the rays
themselves (`shaders/software_rays.glsl`). `bvh.slarp` builds the hierarchies for that on the
CPU: one for every mesh when it is loaded, and three over the instances for every frame in
which something moved, which costs about 0.7 ms in a match. `Gpu.software-rays?` tells that it
is so. Such a GPU always economises.

`TOVERLANTAARN_SOFTWARE_RAYS=1` in the environment does this on any GPU, for the game and for
`replay`. The image is the same but for rounding: an RMS difference below 0.3 in steps of 1/255.

- **The stack of a ray is a private array and not `shared` memory.** A workgroup of 64 rays
  with shared stacks takes 12 kB of it, so only a few run at a time. That cost an RTX 4070 a
  tenth of the frame and an Intel UHD 770 a third.
- **That stack cannot overflow.** The builder gives a hierarchy balanced splits where the best
  ones would need more than half of it (`MOST-WAITING`).
- **Every place in a shader that traces a ray has a copy of the whole traversal in it.** So
  `cache_update` and `direct_light` trace their shadow rays in a loop. In `fog_scatter` and
  `reflection` a loop was slower.

### What it costs

GPU milliseconds for one frame, output 1920 by 1080, the mean of ten shots of five levels, on
an RTX 4070 (`replay` with `passes` 0). *Before* is the version without all of this; without
hardware rays it did not run.

| Lines rendered | Before | Hardware rays | Hardware rays, economising | Software rays |
| --- | --- | --- | --- | --- |
| 1080 | 4.0 | 3.8 | 3.3 | 5.8 |
| 720 | | 2.3 | 2.0 | 3.3 |
| 544 | | | | 2.6 |

The slowest shot takes about 1.6 times the mean. An Intel UHD 770, which is in the processor,
takes 106 ms at 544 lines and 70 ms at 360, over four of the shots: too slow to play.

**Nobody has tried it on a GTX card yet.** A GTX 1650 has about a tenth of the arithmetic of
the 4070 on paper, and about a quarter of its speed in games. So it should take some 14 to 32 ms
at 720 lines, and 11 to 25 ms at 544. That is an estimate and not a measurement.

From before all this, an M4 Pro (20 cores) in low power mode, level Stroe, output 3456 by 2160:

| Lines rendered | GPU time |
| --- | --- |
| 2160 | 67 ms |
| 1200 | 33 ms |
| 1080 | 27 ms |
| 900 | 21 ms |
| 720 | 18 ms |

**Low power mode** holds the GPU of that Mac at about half its clock. Look at
`pmset -g | grep powermode` (1 is low) before you compare times.

### The passes

Shadows, reflections and indirect light are all ray traced. Every point light casts
shadows; there is no limit to how many. The passes are in `slarp/toverlantaarn/shaders/`, and
each says at its head what it does. `record-passes!` in `lantaarn.slarp` lets those that do not
need each other run at the same time, because near its end a pass only waits for its longest
rays. So they do not run in quite this order:

0. **Wind.** `wind` bends the plants: it writes the instance transforms before the TLAS is
   built, so a gust moves the shadows too.
1. **G-buffer and direct light.** `visibility` draws the scene the ordinary way, but writes only
   which triangle is in every pixel, and `gbuffer_visible` finds the surface that goes with
   it. It is the one pass that rasterises. On Metal `gbuffer` traces primary rays instead. `light_grid` culls the
   point lights into a world-space grid. `direct_light` shades with the point lights and the
   sun or moon, with two shadow rays per pixel for the point lights. `shadow_temporal` and
   `shadow_filter` denoise the shadows and not the light, so fire flickers at once.
2. **Global illumination.** `probe_place` puts a screen probe in every tile of 16 by 16
   pixels, and up to 8 adaptive ones where a tile has surfaces that its probe does not cover:
   leaves, a railing, the frame of a painting. `probe_trace` traces 64 rays per probe. Their
   hits look up a world-space irradiance cache (`cache_evict`, `cache_update`), whose points
   are lit from the cache in turn, so light bounces without a limit. A point is lit at the
   position where it was last looked up, so one that lies half under a bank gets the light of
   the half in view. `probe_filter` projects each probe onto L1 spherical harmonics.
   `final_gather` interpolates the probes for every pixel, and traces one short contact ray
   for geometry that is too close for a probe to know: the kerb, the foot of a pin. What that
   ray hits replaces the radiance that the probe has for its direction; `contact_shade` of the
   hour is the weight of it.
3. **Reflections.** `reflection` traces them for wet stone and water, and `reflection_denoise`
   denoises them.
4. **Volumetric fog.** `fog_ground` keeps a map of the height of the ground, smoothed over some
   metres, and the fog of the hour lies on that: deep in a ditch, thin on the dike beside it.
   `fog_reach` finds how far one can see through each column of froxels, and what lies behind
   that is not lit.
   `fog_scatter` fills a froxel grid with that fog, the fog of the bog, and the sand that blows
   off the dunes, lit by the sun or moon, the point lights and the indirect light. The colour
   that the hour gives its fog tints the light of the sky; by a lamp fog is white, or amber
   on blue turns olive. The indirect light and the amount of sand upwind vary slowly, so
   they have a grid of half the resolution (`fog_indirect`). `fog_integrate` integrates along the view rays.
5. **Composite and post-processing.** `composite` puts it together and `transparent` blends
   smoke, sparks and letters over it. Then `taa`, `bloom` and `tonemap`, which also has the
   colour grade, the vignette and the film grain.

Two things in `shaders/materials.glsl` have depth without geometry. Behind a window lies a
room (`room_light`, interior mapping): the ray goes on through the leaded pane into a box with
a candle, curtains, and in one of twelve somebody in front of the light. And within some six
metres of the camera grass is short turf (`turf`), blades one texel wide that the ray is
followed down between.

The weather is in `shaders/weather.glsl`: one wind for everything, and the cloud shadows, which
are part of every evaluation of the sun (`sun_light`).

Sources: Lumen for screen probes in front of a world-space cache
([Wright and others, 2022](https://advances.realtimerendering.com/s2022/SIGGRAPH2022-Advances-Lumen-Wright%20et%20al.pdf),
and its forerunner on [radiance caching, 2021](https://advances.realtimerendering.com/s2021/Radiance%20Caching%20for%20real-time%20Global%20Illumination%20%28SIGGRAPH%202021%29.pptx));
Heitz, Hill and McGuire's *Combining Analytic Direct Illumination and Stochastic
Shadows* (2018) for denoising only the shadows; Wronski's *Volumetric Fog* (2014) for the
froxels.

### The code

- `slarp/toverlantaarn/gpu.slarp` is the interface to the GPU for everything else here. It
  passes each call on to `vulkan.slarp` or to `metal.slarp`, by the system it runs on; both are
  always compiled, so an error in one shows on any computer. `objc.slarp` lets Slarp call the
  Objective-C frameworks of macOS.
- `scene.slarp` holds the scene on the GPU, `particles.slarp` simulates the particles,
  `bvh.slarp` builds hierarchies for rays in software, `budget.slarp` decides how much to
  render, and `lantaarn.slarp` records the passes.
- `blocks.slarp` lists every struct that the CPU and the shaders share, once.
  `tools/bouw_shaders.slarp` writes `shaders/blocks.glsl` from it.
- `tools/bouw_shaders.slarp` makes two shader packs: `toverlantaarn.spirv` for Vulkan, and
  `toverlantaarn.metal`, the same GLSL translated to Metal source. macOS compiles that the
  first time the game runs (some seconds), and caches it. `METAL` is defined for the second;
  only `wind.comp` needs it. The first also has `NAME.software` for every shader that traces
  rays, made with `SOFTWARE_RAYS` defined, and the vertex and fragment shaders.
- With Vulkan the driver compiles the shaders at the first frame, which takes some 3 seconds.
  `vulkan.slarp` keeps the result in `colvekerels.pipelines`, in `%LOCALAPPDATA%` or
  `~/.cache`, and then it is under a second. You can always delete that file.
- `sfeer/toverlantaarn/` is the shell. `scene_sync.gd` reads the scene tree and sends the
  lantern what is there and what changed, so a level stays made of ordinary nodes, and every
  number of an hour or a material is still set in the editor.

The lantern does not read Godot's shaders: a new one has to be written in
`shaders/materials.glsl` too and listed in `KINDS` in `scene_sync.gd`. It leaves out a surface
with a material it does not know. `tests/lantaarn_schrijf_module.gd` prints those as
`unsupported material`.

Alpha testing is expensive: the ray query has to stop at each candidate hit and sample the
texture. So `partition-triangles!` in `scene.slarp` splits a mesh into an opaque geometry and
one with the triangles that have transparent texels, and a mesh without those costs nothing
extra.

### Working on it

```sh
tools/bouw_toverlantaarn.slarp --hier     # shaders and library for this computer
tools/bouw_toverlantaarn.slarp            # for every system; commit bibliotheken/shaders/
BEELD=lantaarn tools/toon_sfeer.slarp     # the sheet of all levels, rendered by the lantern
```

Needs `glslc` (package shaderc) and `spirv-cross`; `tools/haal_shadertools.slarp` builds them
in `build/` when they are not there, for which it takes `cmake`.

The shell changes the scene through one function (`command`), so that can be captured:
`tests/lantaarn_schrijf_module.gd` captures a level to a file, and
`slarp/toverlantaarn/replay.slarp` renders it without Godot, which makes a change to a shader
visible in seconds. `tests/lantaarn_meet_module.gd` prints the frame time and the GPU time of
each pass. Metal only times passes that wait for each other, so from the first call of
`gpu_times` a frame takes a little longer; `replay` with `passes` 0 times the whole frame
without that.

**Is the indirect light right?** `shaders/reference.comp` is a path tracer for it, without
probes or cache: 16 paths per pixel of up to 12 bounces, for as many frames as you ask. That is
far too slow for the game, but it is what `final_gather` should converge to. `replay` with
`reference` renders it and prints the RMS error against it, so a change can be judged by a
number:

```sh
replay PACK LEVEL out.ppm 0 64 1600 900 8 1600 900 1 96      # render the reference too, 96 frames of it
replay PACK LEVEL out.ppm 0 64 1600 900 8 1600 900 1 -1      # measure against the one that is there already
replay PACK LEVEL out.ppm 0 64 1600 900 8 1600 900 1 -1 40   # the same, with the camera moving 40 mm a frame
```

Debug view 8 is the indirect light alone; 0 is the final image. The error
is the same to about 0.01 every time you run it. The GPU times are not: run the old and the new
version in turns, a few times over, to compare those.

The RMS error over eight shots of four levels, in steps of 1/255:

| | One frame | One frame, camera moving | Average of 16 frames |
| --- | --- | --- | --- |
| One probe per tile, contact shade as a grey factor | 8.0 | 7.5 | 6.2 |
| As it is now | 4.4 | 4.6 | 4.4 |

Most of what is left is at the edges of leaves and grass, and where a flame stands close to a
wall. Three things made the difference, in this order: a pixel whose history is rejected
searches the neighbourhood for a valid one before it starts again; adaptive probes; and a probe
that corrects its spherical harmonics with the irradiance for its own normal, because L1 alone
made sand under a blue sky too red.

A covered window is not drawn on a Mac, and then the lantern does not render either. The
modules that take pictures draw by hand (`RenderingServer.force_draw`), so they work all the
same.

## Network model

One peer hosts and has authority over the world; offline play is a host with
no clients. Each client simulates its own kolver and streams it to the host,
so movement answers at once. The host simulates balls and pins and streams
them down; clients draw them 100 ms in the past and interpolate. A body that
comes to rest is confirmed with one reliable message, so every peer agrees on
where it stopped. Someone who joins late receives every set in its current
state, the level included.

A session can hold several matches, one after the other (`ctx.travel`). The
host numbers them, and every packet carries the number of the match it was
sent in. A packet of another match is dropped, so nothing left over from the
old one reaches the new. What a client sends while it still loads is kept and
goes out when it is ready. Someone who joins, or who loads slowly, gets the
current match in its current state.

**Two ways in.** `core/net/transport.gd` is how peers reach each other.
`enet_transport.gd` is an address and a port. `steam_transport.gd` goes over
Valve's relays: the host opens a friends-only lobby (`steam_room.gd`) that
carries its Steam id, and a guest who enters the lobby, by invite or by code,
connects to that id. The host turns away who is neither in the lobby nor a
friend. The game starts Steam when the menu shows; `--solo`, `--host`,
`--join` and headless runs leave it alone until then.

The app id is 480, Valve's public test app, until the game has its own. All
who try out Steam share it, so our lobbies carry a mark. It will do for
playtests; a release on Steam needs an id of our own.

The welcome carries `config/version`, and a guest with another version is sent
back to the menu with a line that says so.

Every peer must have the same scenes. Live edits from the editor reach only
the game that editor started.

Movement is trusted from the client. That is right for co-op among friends and
would have to change for anything competitive.

## Tests

The tests, and nearly all other scripts here, are Slarp scripts. They start like any
program, on Linux and on a Mac, and need nothing but Godot: the first one you run
fetches the compiler and builds it (`tools/slarp`). What they share is in
`tools/gedeeld.slarp`, and `tests/net.slarp` for the peers of a network test.

What draws (`tools/toon_sfeer.slarp`, `tools/toon_model.slarp`, `tools/maak_plaatjes.slarp`,
the scenarios of `.claude/skills/verify-torengolf/`) does so on a virtual screen,
which `tools/met_scherm.slarp` makes: Xvfb on Linux. A Mac has none, so there a small
library (`tools/met_scherm.m`) is loaded into Godot. It keeps the window off the
screen, leaves the focus and the mouse alone, and lets Godot draw all the same. You
can go on working while it runs. `clang` builds it the first time.

```sh
GODOT=/path/to/godot tests/alles.slarp             # what a change can break, side by side
ALLES_OPNIEUW=1 tests/alles.slarp                  # every test
GODOT=/path/to/godot tests/alles.slarp loop smoke  # only the tests named
GODOT=/path/to/godot tests/tweemaal.slarp          # twice, and compare the logs
```

`tests/alles.slarp` builds the Slarp core if it changed, lets Godot import what is
new, runs the tests and prints a line as each one ends. All of them take about 25
seconds on a machine with 20 threads and nothing else to do. The longest tests
start first. No test waits for the wall clock.

On Linux it leaves out a test when nothing the test looked at has changed since it
passed, and says how many it left out. A small library (`tests/gelezen.c`, built with
`cc`) writes down which files of the project a test opens, lists or asks about, and
`tests/gelezen.slarp` compares those. What it knows is in `.godot/alles_gelezen/`. A
test that you name always runs. The library does not see what a program in Slarp
reads, so a test in Slarp that reads files of the project itself is `always` in the
table of `tests/alles.slarp`, and not `program`.

- Every test runs with `--fixed-fps 60`. Godot then steps the game one tick
  per frame, as fast as the machine computes it. So the game must time
  things with `core/clock.gd`, never with `Time.get_ticks_msec()`.
- `--seed=1` gives the same random numbers every run. What the game decides by
  chance comes from `ctx.chance`; what only looks or sounds different uses
  `randf()`, so a sound more or less never changes a match.
- The peers of a network test compute their frames at the same time, but take
  turns to use the network, so they stay on the same tick. `tests/net.slarp` starts
  them with `--lockstep`; `core/net/lockstep.gd` says how the turns go.
- Nobody hears a headless peer, so its orchestra does not wait for the sound card:
  it makes the sound of a frame every frame (`modules/muziek/orkest.gd`), some forty
  times as fast as one listens.
- `tests/thuis` holds the settings for test runs: one worker thread and no
  log file. `project.godot` reads `user://override.cfg`, and the test
  scripts make `tests/thuis` the home of `user://`.

A test therefore plays the same way every time, however busy the machine
is. `tests/tweemaal.slarp` checks that: it runs the tests twice and compares
the logs. Leave `--fixed-fps 60` off a command below to watch the same test
play in real time.

```sh
GODOT=/path/to/godot tests/smoke.slarp
```

Starts a headless host, a client that walks, bowls a ball into the pins,
drives a second one down the lane and blast-jumps, and a client that joins
afterwards. It passes when all three agree on where everything ended up. It
plays on the test bench, `tests/toetsbank.tscn`: a ruleset only for tests, with
no more than a kolver and a ball need, on a frozen level, so the real levels can
change freely.

```sh
godot --headless --fixed-fps 60 --path . -- --solo --ruleset=res://tests/toetsbank.tscn --with=loop:res://tests/loop_module.gd
```

Checks movement: speeds, jump height, bunnyhopping, stairs, crouching under a
ceiling and being launched. Put another module in `--with` to check something
else. These all build their own blocks far above the level:

| Module in `tests/` | Checks |
| --- | --- |
| `loop_module.gd` | The movement above. |
| `dras_module.gd` | The bog, `loop.dras`, a blast out of it, a carrier and `launch_local`. |
| `opstap_module.gd` | Which decks a kolver can get onto from the square, from the bog and from another deck. |
| `surf_module.gd` | Surfing a line of three glijbanen built through the `structures` service. It needs the bouwsels module; see its header. |
| `glijbanen_module.gd` | How the afdaling, bocht and aanloop join, that an end near a free end is pulled to it, fine turning on open ground, and a surf line over all of them, with the speed and energy over every joint. Then a glijbaan drawn out (where it may begin, its length, price and height, what its far end joins), and a drawn line and a line that bends, both ridden. |
| `navigatie_module.gd` | Stairs and ladders, built the same way, then walked and climbed. |

```sh
godot --path . -- --solo --with=shot:res://tests/shot_module.gd --shot=/tmp/shot.png
```

Saves one screenshot (of the korpshuis, or of the `--ruleset` you add) and quits; see `tests/shot_module.gd` for the options.

The modules of a match each have a test that adds the module to a bare
ruleset (`tests/oefenkaal.tscn`, on the frozen level
`tests/oefenbaan.tscn`). The command is at the top of each file. Their
expectations follow the scenes' numbers, so tuning does not break them.

- One module each: `geesten_module.gd`, `golven_module.gd`,
  `schatkist_module.gd`, `torens_module.gd`, `bouwsels_module.gd`,
  `bouwmenu_module.gd`, `ambachten_module.gd`, `aanwas_module.gd`,
  `aanwas_boog_module.gd`, `web_module.gd`, `aanvoer_module.gd`,
  `bestorming_module.gd`, `streken_module.gd`, `kunsten_module.gd`,
  `parcours_module.gd`, `stoot_module.gd`, `uittreding_module.gd`,
  `vlieger_module.gd` and `effecten_module.gd`.
- `scherm_nep.gd`: the screens through every state, with stand-ins; in a window
  it also takes pictures.
- `gildetafel_module.gd`: where the book opens.
- `pop_module.gd`: a doll takes shape with the nodes its player takes, wears
  the hat and takes the face.
- `inslag_module.gd`: the impact of a struck ball.
- `slag_module.gd`: the cooldown, what each stroke does, keys 1 to 3.
- `ritten_module.gd`: riding a zipline and being thrown by a launcher, with
  measured speeds and heights.
- `duinen_module.gd`, `stroe_module.gd` and `wiron_module.gd`: the levels.
  Their roads are free, their veins can be reached, towers fit beside the
  roads.
- `agenda_module.gd`: the lesson of the first level, point by point.
- `korpshuis_module.gd`: a scripted kolver takes every way up to the bell and
  gets away from every place it can stand on. That last part is long and runs
  beside the rest, as `korpshuis_terug`.

Over the network:

- `geesten_net.slarp`, `golven_net.slarp`, `torens_net.slarp`, `bouwsels_net.slarp` and
  `aanwas_net.slarp` run a host, a client and a late joiner for one module each.
- `stoot_net.slarp`, `uittreding_net.slarp` and `vlieger_net.slarp`: who is pushed,
  whose mind is out, and where a plane flies and bursts, the same on every peer.
- `ritten_net.slarp` has a host and a client that each must see the other's grab,
  release and launch.
- `hoeden_net.slarp` has a host, a client and one that joins when the client has
  left, with the client's file: no two wear the same hat, every doll shows its
  player's hat, face and growth on every peer, a hat that is worn is refused,
  and a choice comes back from the file.
- `hoeden_reis_net.slarp` takes three players on a journey and checks that
  everybody still wears the same.

```sh
godot --headless --fixed-fps 60 --path . -- --solo --ruleset=res://tests/oefenspel.tscn --level=res://tests/oefenbaan.tscn --with=figuur:res://tests/figuur_module.gd
GODOT=/path/to/godot tests/figuur_net.slarp
```

The first checks that the classes' figures have their clips and follow the
kolver: standing, running, sideways, backwards, in the air, crouched, winding
up, striking and gestures. The second runs a host and a client that each must
see the other's figure do it. `tests/figuur_shot.gd` saves a picture of every
movement, to check by eye.

```sh
GODOT=/path/to/godot tests/spel_net.slarp
```

A whole match over the network: a bot plays on a headless host, one
client joins and picks the other class, one joins late. It passes when all
three see the same wave, lives, coins, towers and classes at the same
moments.

`tests/reis_net.slarp` takes a host, a client and a late joiner through several
journeys and checks that no packet of one match reaches another.
`tests/veldtocht_module.gd` plays a small campaign alone: shut gates, a ball
through a gate, calling a journey off, winning, losing, the save file.
`tests/veldtocht_net.slarp` does it with three peers, which must see the same
campaign at the same moments. `tests/alles.slarp` runs all three.

`tests/muziek_module.gd` checks the music without a sound card, on an
orchestra that only writes down what it is told:

- **The notation** and the chords.
- **The conductor**, on a small track made in the test: which phrase at which
  pressure, the bridge, an act change, parts that come and go, a stinger, an
  ending, the same music twice from the same seed.
- **The tide:** the lull, the cadence into it, a flood on the clock with its
  first bar within two ticks of it, a flood called early, one that never comes,
  an act that begins with its wave, and the music after the match.
- **Two conductors on one match**, the one handed the other's bars late,
  unevenly and on a clock of another speed. They must strike the same notes in
  every bar and stay within a quarter of a second, and must play on without a
  gap when bars come far too late.
- **Every match track** in `modules/muziek/muziek.tscn`. A track must be sound
  and have three acts and two endings. Over three made-up matches (calm, hard
  in the middle, lost) it must never strike a note that still sounds, play
  clearly more in its third act than in its first, play more and with other
  instruments in a hard middle than in a calm one, and reach its third act at
  about the tempo it was written at. The piece of the hub is checked as what it
  is.
- **Every act's lull:** rest phrases that differ after a calm and a hard wave
  and play less than the flood, no part against its tide, a cadence and a
  pickup that are not silent, and a flood that lands on its bar.
- **What `answers()` says** must be what sounds, for every event and track, in
  a flood and in a lull. `effecten_module.gd` checks that the effects then stay
  silent.

`--muziek-verslag=FILE` writes what it counted.

`tests/pers_module.gd` unpacks every bank of the instruments, tries broken ones
and prints how long the instruments of each track take.

`tests/babbel_module.gd` checks the talking orchestra: a line that is said to its
end, cut short, or whose speaker is freed; more talkers than fit; the same seed
twice; the pieces in a level; a match that ends in the middle of a sentence.
`tests/alles.slarp` runs it twice. `babbel` has only the game's clock;
`babbel_klank` has the real engine, and there the music must strike the same
bars with and without a talker.

More tests run the real engine:

- `tests/muziekkamer_module.gd` presses the buttons of the music room while it
  plays, so it takes the seconds it takes (about 25). `--muziekkamer-stil`
  tries the room with nothing to play on, `--muziekkamer-zonder` without the
  module `muziek`, and in a window `--muziekkamer-shots=DIR` takes pictures.
- `tests/muziek_net.slarp` lets a host, a client and a late joiner play and
  compares the bars they played, once with a host that hears the music and once
  with a silent one. It takes about 27 seconds. On a very busy machine it can
  fail, because bars then arrive late; run it alone to be sure.
- `tests/muziek_opname_module.gd` and `tests/babbel_opname_module.gd` are not
  tests: they record a track (see "The music") and talk (see "The orchestra
  talks").

None of them can hear. How a track sounds is judged in the music room.

```sh
godot --headless --fixed-fps 60 --path . -- --solo --ruleset=stroe --veldtocht-terug=0 --with=speel:res://tests/speel_module.gd
```

A bot plays a whole match and prints how each wave went: for checking that
the systems hold together, and for balancing. It can play towers only
(`--speel-slaan=0`), balls only (`--speel-torens=0`), any class, better or
worse aim, with or without picking up coins; `--golven-difficulty=1.5` tries
a harder match without editing a scene. `--speel-tempo=8` is quicker but coarse
(a ball moves metres per tick), so judge the balance without it. See the top of
the file.

## Not there yet

- Playing through Steam was tested with a stand-in for Steam
  (`tests/steam_kamer.gd`, `tests/steam_net.slarp`), not yet between two accounts.
- An invite works while the game is open. Starting the game from an invite
  (`+connect_lobby`) needs an app id of our own; with 480 Steam starts Spacewar.
- Inviting has a key (`I`) but no controller button.
- No host migration: when the host leaves, the session ends.
- The balance is a first round, measured with one bot and no people. It won
  the dunes every time in 8 to 11 minutes (with slower levelling than the game
  has now) and Stroe in 10 minutes, mostly by a small margin. Wiron and teams
  of more than one were not measured.
- The sounds are synthesised.
- The voices of the orchestra were set by measuring (pitch, loudness, how far the
  vowels differ), not by ear. English words are read by the Dutch rules.
- The tracks and sounds were written and measured (levels, timing, which parts
  play when), hardly listened to. The music room is the place to judge them.
- A wave lands on its bar when the ebb is ten bars or longer. In a shorter ebb
  the tempo cannot bend enough and the wave comes up to a third of a bar off.
- The Windows music library is the upstream release without the shutdown
  patch. Under wine it closes cleanly. Should it crash on a real
  Windows, `tools/bouw_barelymusician.slarp windows` builds a patched one.
- The figures' movements were judged from pictures, not from playing. The
  box figure of a ruleset without classes does not move its limbs.
- A zipline rider keeps the figure's in-the-air pose; there is no hanging
  pose, so the strap to the rope ends above the head, not in the hands.
- The look was tuned from pictures on two machines (an RTX 4070 and a Mac). On
  an Apple M4 Pro at 1920 x 1080 the great hall, the heaviest view, takes about
  40 ms a frame on *Hoog*, 26 on *Midden* and 13 on *Laag*. Weaker cards are
  not measured. Three quarters of a frame go to lighting, not to triangles.
- Sun shafts read best from above and toward the sun. From eye height they
  are a soft glow.
- One campaign. The other places on the map, Eirland and the Glazen Berg among
  them, are ideas in [rough-ideas.md](rough-ideas.md).
