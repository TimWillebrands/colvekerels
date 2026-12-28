![Three wooden dolls with clubs, one with a teapot for a hat, guard a pile of cheese on a market square at night. Skeletons come up the road out of the mist, and a glowing ball hangs in the air.](docs/kop.jpg)

# Colvekerels

**Hit golf balls at ghosts before they steal the cheese.** A free game for one
to six players on the same side: part golf, part tower defence, in a steam-age
Netherlands that never drowned.

It is winter in Veenwoude, a village in the bog, and the great feast is three
days away. Twenty cheeses must lie on the table that night. That is the oath,
and the oath holds the dike.

The Waterwolf knows the rules too. He sends no water. He sends cheese thieves.

The village has no army, only its golf guild. You have just joined.

## What you do

You play a *kolver*: a wooden doll with a club, a lantern and a silly hat. The
dead come out of the mist and walk down the road to the cheese. You and your
friends stop them there.

- **Strike.** Drive a ball low and far, lob one that bursts on the first thing
  it touches, or roll one that gets hotter as it goes, until it throws sparks
  and ploughs through several ghosts.
- **Build.** Put up towers beside the road that shoot arrows, blow the ghosts
  back or slow them with ice. Lay decks, slides and ziplines to get across the bog,
  which holds on to anyone who steps in it.
- **Fly.** Aim a blast at your own feet and it throws you through the air.
- **Grow.** You start as a blank piece of wood. What you learn shows on your
  doll: a face, a coat, a boiler on its back, wings. No two look alike.

The cheeses are your lives. A thief takes one. A Bullebak, the big one, takes
four. When they are gone, so is the feast.

You can be a Mepper, who hits hardest, a Bouwkundige, who builds cheaper and
faster, a Hardrijder, who outruns everybody, or a Ratelaar, who would rather keep
swinging than aim. The hat is a separate choice,
and a serious one: clog, teapot, saucepan, flowerpot, windmill and more, and
nobody may wear the same one as you.

The music is written while you play. It hears how the match is going, and gets
louder and madder when it goes badly.

There are two places to defend so far, the cheese market and a park at dusk,
and a yard to practise in. The game itself speaks Dutch.

## Get the game

**[Download the latest version](https://github.com/TimWillebrands/colvekerels/releases/latest)**
and take the file for your computer. You need a graphics card that supports
Vulkan.

- **Windows 10 or later:** the file that ends in `setup.exe`. Windows will warn
  you about an unknown publisher, because the program is not signed: choose
  "More info", then "Run anyway". The Windows version has only been tried
  under Wine so far, so if something breaks on your PC,
  [tell us](https://github.com/TimWillebrands/colvekerels/issues).
- **Arch Linux:** the file that ends in `.pkg.tar.zst`. See
  [Arch Linux](#arch-linux).

Then choose **Alleen spelen** to play alone. To play together, everyone needs
the same version. One of you chooses **Spel hosten** (host a game); the others
fill in that player's address and choose **Meedoen** (join). In one house that
works once the host's firewall lets the game through. Over the internet the
host must also forward UDP port 24565 in the router, or you all use a VPN.

## How to play

| Key | What it does |
| --- | --- |
| `W` `A` `S` `D` | Move |
| `Space` | Jump. Hold it to keep your speed from hop to hop. |
| `Shift`, `Ctrl` | Sprint, crouch |
| Left mouse | Hold to wind up, release to strike. The Ratelslag strikes for as long as you hold it. |
| `1` `2` `3` (`4`) | Choose a stroke. `R` or the mouse wheel takes the next one. |
| Right mouse | Blast. Aim at your feet to jump with it. |
| `Q` | Hold for the build wheel. A short tap puts away what is in hand. |
| `G` | Begin the first wave, or call the next one early, which pays |
| `X` | Sell the tower, or remove the piece, you look at |
| `Tab`, `C` | Open the guild's book, or change class (see below for where) |
| `K` | The hat rack |
| `T` | Stand the pins up again, where there are pins |
| `Esc` | Free the mouse |
| `F3` | Debug overlay |

#### With a controller

Pick one up and press a button: the hints on screen change to its buttons, and
back when you touch the keyboard or mouse. PlayStation controllers get their own
names.

| Button | What it does |
| --- | --- |
| Left stick | Move. Click it to sprint until you stop. |
| Right stick | Look |
| `A` or `LB` | Jump. `LB` leaves your thumb on the stick, for hopping and surfing. |
| `B` | Crouch |
| `RT` | Hold to wind up, release to strike. With something in hand: build it. |
| `LT` | Blast. With something in hand: one step back, or put it away. |
| `RB` | Hold for the build wheel, point with the right stick, let go to take |
| D-pad left, right | Change stroke. With a piece in hand: what the mouse wheel does. |
| `X` | Sell or remove what you look at. With a piece in hand: turn it. |
| `Y` | Begin or call the next wave |
| `Start`, D-pad up | Open the guild's book, or change class |
| `Back` | The hat rack |
| `R3` | Stand the pins up again |

In the Gildehof `Y` starts the spirits and D-pad down clears the field. In a
screen the left stick or D-pad moves, `A` takes and `B` closes. In the book `LB`
and `RB` change page, `LT` and `RT` zoom, and `Y` changes class. Joining a game
still takes a keyboard, for the address.

### Where you start

The game starts in the Gildehof, the guild's practice yard (the makers call it
the *proefbaan*, the test range). You stand between the story board and the
guild table, with a gate on either side: the village and its cheese market on
the left, the park De Warande on the right. The park opens once the cheese
market is won.

Strike a ball through a gate, or stand still in it, and everyone leaves for
that chapter after a countdown. Using a gate while the countdown runs calls it
off. A gate in the chapter leads back the same way, and after a win or a loss
everyone is brought back.

### The strokes

Each stroke wants time to recover, and changing stroke does not get around
that.

- **Drijfslag:** flat and fast. It zooms in while you wind up and hits one
  spirit, harder the farther the ball has flown.
- **Boogslag:** the only one that explodes. At the first thing it touches,
  ground, wall or spirit, the ball bursts, pulls the spirits around it together
  and hurts them all.
- **Rolslag:** grows as it rolls. The ball colours, then glows, then throws
  sparks, and each time it hits harder and goes through more spirits. When it
  slows down it cools, back through those stages, and loses that power again.
- **Ratelslag:** only the Ratelaar has it. Hold the button and a stream of
  marbles flies out, five a second, straight away and never quite straight. It
  sweeps up thieves and wisps without much aiming. A marble does little, so
  it takes long over a Bullebak, and the Ratelaar's other strokes hit 20% softer.

### Coins, points and the book

Spirits drop coins. Walk over them to pick them up; what is left lying is swept
up for half when the wave is beaten.

You spend points in the guild's book: your own on a web of linked nodes, the
team's on the guild's tree. Where a level has a guild table, the book lies
there. Walk up to it before the first wave or between two waves and it opens by
itself, once per visit; `Tab` opens it there again (during a wave too), and `C`
opens it to change class between waves. Away from the table those keys only say
where the book lies. In a level without a guild table they open it everywhere.

In the book, click a glowing node to take it, or walk the web with the arrow
keys and press `Enter`. Drag to pan a page, zoom with the mouse wheel (or `+`
and `-`), and hover a node to read what it gives.

### Building

Hold `Q` for the build wheel. Its groups lie around the middle: Torens
(towers), Basis (the basics), Glijbanen (slides) and Navigatie (getting
around). Steer the mouse toward a group and its kinds fan out beyond it as
cards. Let go to take up the kind the needle points at, or click it.

- Only the direction counts, so a flick does it. A twitch stays on the seal in
  the middle, where letting go chooses nothing; right mouse and `Esc` choose
  nothing either.
- A number key takes that kind of the group the wheel shows. Key 1 is the card
  on the left, or on top.
- The text beside the wheel names the kind under the needle and its price, says
  in red when the purse is short or how the guild unlocks it, and says what
  letting go of `Q` does.
- While the wheel is open the view stays still, nothing is struck, blasted or
  placed, and no other key acts: `Tab`, `C` and `G` wait until it closes.

The panel at the bottom shows what is in hand: a tower or piece with its price
and how to place it, or else the stroke, whether the club is ready, and the
other strokes.

**A tower** goes anywhere beside the road. Left mouse builds; right mouse or a
tap of `Q` puts it away.

**A piece** is placed with left mouse and stays picked for the next one. Right
mouse steps back.

- The ground outside the market square is bog, so the way out starts at the
  square's edge. Yellow rings mark the free spots along it; a deck aimed at one
  stands there with its outer edge on the square's edge.
- Look past a deck's far edge (over water, a bank or the bog) and the next one
  lies against it, level. Look at its middle and the next one stacks. At open
  ground it lands on a grid.
- `R` turns a piece a quarter. The mouse wheel tries the other ways it fits: a
  bend bends the other way, a drop rises instead. On open ground the wheel
  turns it finely, 15 degrees a notch for the slides.
- Standing in the bog, the line under the crosshair says so and names the key
  that gets you a deck.
- Nothing stands on the road, but you can build over it. Stack four decks
  beside it, lay the next ones level from the top one's edge, and the spirits
  walk under. Lower than that the ghost of the piece turns red with "Te laag
  boven de weg" (too low over the road).

**A slide** (*glijbaan*) takes two clicks: where it begins (on a free edge or
end, or on open ground) and where it ends, 2 to 16 m on. The label over it says
how long it is and what that costs. The mouse wheel moves its far end up or
down, half a metre a notch; by a free edge or end the far end joins that
("sluit aan"). Aim aside and a slide that begins on an edge heads off, up to
7.5 degrees, still flush against that edge. Its far face turns twice as far, so
the next one carries on along the bend.

### Getting around

- **Zipline** (*tokkelbaan*): takes two clicks, one per pole. Jump under the
  rope, from a deck or firm ground (the bog holds you), and you catch it. You
  slide downhill, keep the speed you came with, and fly on past the far pole.
  `Space` jumps off, `Ctrl` lets go. With the guild's Stoomhaak (steam hook)
  `W` and `S` drive you along the rope, uphill too.
- **Launcher** (*springplank*): run onto it and it throws you about 6 m up,
  high enough to catch a rope above it.
- **Stairs** (*trap*): rise one deck level and chain into a staircase.
- **Ladder:** walk toward it and you take hold, from the bog too. `W` climbs,
  `S` goes down, `Space` lets go with a hop away, `Ctrl` drops, and at the top
  `W` steps onto the deck. To climb down, step backward off the edge it hangs
  from.

### Your doll and its hat

Your doll takes shape with every node you take on the web: eyes and a nose,
your class's coat, trousers, hair, a collar. Which nodes you take decides what
it wears and how it is built: a boiler on its back, epaulettes, wings, skates,
a chain of office, heavy arms or lean legs. A new level alone changes nothing
on it; spend the point.

Players tell each other apart by their hats. `K` opens the hat rack anywhere.
Take a hat nobody else wears (click it or press its number), or another face.
The game remembers both for the next time.

---

# Making the game

Everything from here on is for who wants to run Colvekerels from source, change
it or add to it. Most changes need no code: see
[Where to change what](#where-to-change-what). Read
[The seam](#the-seam) before you write a module,
[docs/design.md](docs/design.md) before you change anything a player sees, and
[docs/rough-ideas.md](docs/rough-ideas.md) for where it might go.
[Not there yet](#not-there-yet) lists what is missing.

Two milestones stand. **Speelgoed** (the toy) is a test course with kolvers
that run and blast-jump, balls, a block of pins, and a network session that
keeps all of it in step. It asks one question: is hitting things with a ball
fun? **Kaasmarkt** (the cheese market) is one getting-started level, six waves
long, that tries the systems together. Around them came the *proefbaan* and
the campaign de Kaasnacht, with De Warande as its second chapter (see
[A campaign](#a-campaign)).

## Run from source

You need Godot 4.8, without export templates. The repository includes SUCC,
barelymusician and the native Slarp conductor; the two music extensions load
automatically. After a fresh clone, open the project in the editor once, or run
`godot --headless --import`, so Godot knows its classes.

| In the editor | What it does |
| --- | --- |
| F5 | The menu: play alone, open a session (host) or join one by address. Arrow keys or `Tab` and `Enter` choose, `Esc` quits. |
| F5, then `Muziekkamer` | The music room: the music of a match with no match around it. See "The music". |
| F6 on a level (`levels/*.tscn`) | Plays that level offline. |
| F6 on a ruleset (`rulesets/*.tscn`) | Plays that ruleset offline. |

From a shell:

```sh
godot --path . -- --solo                     # straight into an offline match
godot --path . -- --host                     # open a session on port 24565
godot --path . -- --join=192.168.1.20        # join one (address[:port])
godot --path . -- --solo --ruleset=speelgoed # the toy: a test course and pins
godot --path . -- --solo --ruleset=kaasmarkt # straight into the cheese market
godot --path . -- --solo --ruleset=warande   # chapter 2: the park, a winding lane at dusk
godot --path . -- --solo --level=proefbaan   # another level than the ruleset's
godot --headless --path . -- --host          # dedicated host, no window
godot --path . -- --solo --ruleset=muziekkamer # straight into the music room
godot --path . -- --solo --muziek=uit        # no music; --muziek=dwaallicht plays that track
```

Without `--ruleset` a session starts in `proefbaan`: every system, no waves,
and the gates of the campaign. `--ruleset` and `--level` count for the first
match only; a journey through a gate brings its own.

Rebind keys in Project Settings, Input Map.

## Where to change what

Almost everything is a scene or a property. Code is for behaviour.

| To change | Open | And edit |
| --- | --- | --- |
| A level | `levels/proefbaan.tscn` | Move, turn, size and add pieces. |
| The test range: dummies, spirit sources, pieces that stand from the start | `levels/proefbaan.tscn` | `Oefenpop` is a spirit that stands still and comes back (kind, health, board). `Geestenbron` sends walkers down its lane while G is on. `Bouwwerk` is a build piece placed in the level. Add them from `bouwdoos/`. |
| The Gildehof: the gates, the story board, the guild table | `levels/proefbaan.tscn`, node `Tocht` | Move and turn them. Keep x -5 to 5 before the strike range clear. The size of the board's letters is `title_size` and `text_size` on `Kroniek`. |
| The Gildehof's dressing: banners, pennants, feast table; the village and the park in the distance | `levels/proefbaan.tscn`, nodes `Feest` and `Verte` | Move them. The models are `vaandel`, `slinger` and `feesttafel`. |
| The test range's purse, points, boards and meter | `rulesets/proefbaan.tscn` | Nodes `schatkist`, `aanwas` and `proef`. |
| A campaign: its story, its chapters, their order | `veldtochten/kaasnacht.tres` | `prologue`, `hub`, `chapters`; each chapter's `ruleset`, `requires` and texts. See "A campaign". |
| How long a countdown to a journey runs, the words on the gates | `modules/veldtocht/veldtocht.tscn`, or the node `veldtocht` in a ruleset | `start_seconds`, `leave_seconds`, `return_seconds`, `gate_rest_seconds`, the Words group. |
| A gate: where it leads, its doorway, its sign | The `Tochtpoort` in a level | `chapter`, `doorway`, `doorstep`, `hold_seconds`, the sign's size, place and colours. |
| How a kolver looks | `modules/kolvers/kolver.tscn` | Under `Rig/Lijf`: `Figuur`, the doll (`figuren/pop.tscn`; a class puts its own there), and `Spiegellicht`, the light on its face while the hat rack is open. |
| How a doll takes shape: after how many nodes of the web each part and paint comes, what a node can dress it in, how much dolls differ, their colours, where the hat sits | `modules/kolvers/figuren/pop.tscn` for all, or one class's scene | The root's groups Taking shape (`appears_at`, `painted_at`, `own_shape_at`, `change_seconds`), Dressing (`trimmings`: a name and the parts it puts in sight; `accents`: a name and the limbs it makes thicker or leaner; `accent_range`), Paint (`paints`, `wood`, `colours`), Own shape (the ranges a face picks from) and Hat (`hat_line`). A class's scene sets `coat` and `kit`: the tool it holds from the start. Run `figuren/pop_proef.tscn` (F6) to see what each big node makes of every class (`goals`). |
| The hats: which there are, their order and names | `modules/hoeden/hoeden.tscn`, and a `.tres` per hat beside it | `hoeden`: the list, in the order of the hat rack and of handing out. A hat has `id`, `label`, `model` and `icon`. `file` is where a player's choice is kept. See "The doll and its hat". |
| The hat rack: how near the view comes, its lines | `modules/scherm/kapstok.tscn`, `kapstokvak.tscn` (one card); `modules/scherm/scherm.tscn` | On the rack `view_zoom`, `taken_text`, `face_later_text`; on a card the texts and `focus_scale`; on the module, Hat rack: `rack_text`, `rack_text_seconds`, `no_hats_text`. |
| How a kolver moves, its height, the camera distance | `modules/kolvers/kolver_loop.tres` | Speed, friction, gravity, jump, crouch, sprint, step height. |
| How the bog holds a kolver | `rulesets/kaasmarkt.tscn`, node `kolvers` | The Bog group: `bog_speed`, `bog_jump`, `bog_landing_keep`. |
| The mist on the bog: on or off, thickness, height, colours, glow, drift, how it reacts to a kolver | The level, its boggy `Veld` (`levels/kaasmarkt.tscn`, node `Grond/Veld`) | The Mist group: `mist`, `mist_colour`, `mist_deep_colour`, `mist_thickness`, `mist_height`, `mist_edge`, `mist_clear_near`; Glow: `mist_glow_colour`, `mist_glow`, `mist_glow_wisps` (the wandering lights); Veils: `mist_veil_size`, `mist_veil_speed`, `mist_drift`; Stir: `mist_stir`, `mist_stir_reach`, `mist_stir_settle`. All work live in the editor. |
| How the veils of the mist are drawn, and the clouds they are drawn from | `bouwdoos/veennevel.gdshader`, `bouwdoos/veennevel_ruis.tres` | The shader (`VEILS` is how many lie above each other: fewer is cheaper); the noise's `frequency`, octaves and warp. |
| A ball: mass, bounce, size, look | `modules/ballen/bal_klei.tscn` | The RigidBody3D and its children. |
| A pin | `modules/kegels/kegel.tscn` | The same. |
| The strokes: cooldown, loft, speed, damage, impact, growth, zoom, preview line, how many | `modules/slag/slag.tscn` | The `soorten` list; each kind's groups are Flight, Hitting spirits, Growth with distance flown, Growth with distance rolled (also the speed below which a ball cools, `cools_below`, and how fast, `cooling_rate`) and Aiming. |
| How a rolling ball colours, glows and throws sparks | `modules/ballen/gloed.tscn` | The root's colours and energies, `heat` (0 to 3) to look at a stage in the editor, and the nodes `Licht`, `Halo` and `Vonken`. |
| The blast, the wind-up time, ball limits | `rulesets/speelgoed.tscn` | The module node's properties. |
| Which systems are in the game | `rulesets/speelgoed.tscn` | Add, remove or swap child nodes. |
| The HUD, the wind-up bar | `modules/hud/hud.tscn`, `modules/slag/slag.tscn` | The `Scherm` layer and its controls. |
| The start menu: its words and layout | `core/shell/menu.tscn` | The controls. `{poort}` in the host button’s tooltip becomes the port. On the root, `no_address_text` and the styles of the status note. |
| The paper look of everything a player reads: fonts, colours, buttons, sheets | `sfeer/papier/thema.tres` | The one theme, used by the menu, the screens and the debug lines. Its `Opschrift` styles are for text in the world (`sfeer/papier/opschrift.gd` gives them to a `Label3D`). |
| The pictures of the paper look: parchment, ribbon, bars, icons | `sfeer/papier/beelden/maak_beelden.py` | The colours and amounts at the top; run it to draw the pictures again. |
| What only the start menu has: larger letters, wider margins, the focus ring, the address field | `core/shell/menu_thema.tres` | A small theme on the menu's `Kolom` and `Voet`. What it does not name comes from `sfeer/papier/thema.tres` on the menu's root. |
| The village behind the start menu | `core/shell/decor.tscn` | Move the houses, the lights and the camera `Kijker`. It is built when the menu shows and freed when a match starts. |
| Keys and buttons | Project Settings | Input Map. |

For the cheese market:

| To change | Open | And edit |
| --- | --- | --- |
| The waves: which spirits, how many, how close, how tough | `modules/golven/golven.tscn` | The `waves` list. A wave has groups (kind, count, interval, delay) and an `hp_scale`. `difficulty` makes the whole match harder or easier. |
| What a wave pays, the pause between waves, more players | The same | `wave_bonus_*`, `eb_seconds`, `count_per_extra_player`, `hp_per_extra_player`. |
| A kind of spirit: hp, speed, reward, cheeses it steals, gait | `modules/geesten/soorten/*.tres` | Its properties. |
| A spirit's look, glow and hit shape | `modules/geesten/geest_*.tscn` | The model, `Raak/Vorm`, `glow`, `eye_glow`. |
| What a ball does to a spirit | `rulesets/kaasmarkt.tscn`, node `geesten` | `damage_per_smak`, `pass_cost` (how many it goes through), the knock-back, `push_share`. Under Impact, what a Boogslag does where it explodes, at its first touch: `suck_radius`, `suck_metres` and `suck_seconds` (the pull), `impact_radius`, `impact_share` and `impact_edge` (the damage). What each stroke makes of these is on the stroke itself (`modules/slag/slag.tscn`). |
| A tower: cost, damage, rate, reach, chill, splash, gust | `modules/torens/pijltoren.tscn`, `windmolen.tscn`, `ijspegeltoren.tscn` | The root's properties. |
| Where a tower may stand, the refund | `rulesets/kaasmarkt.tscn`, node `torens` | `reach`, `road_margin`, `tower_gap`, `max_slope_deg`, `overlap_margin` (how far its `Vorm` shrinks before the check, so a deck may lie flush against it), `sell_refund`. |
| A piece to build with: cost, name, lock, look, shape | `modules/bouwsels/vlonder.tscn`, `glijbaan.tscn`, `glijbaan_afdaling.tscn`, `glijbaan_bocht.tscn`, `glijbaan_aanloop.tscn`, `tokkelbaan.tscn`, `springplank.tscn`, `trap.tscn`, `ladder.tscn` | The root's properties (a zipline's `min_length`, `max_length` and rope too), the model, the collision shapes. |
| How finely the mouse wheel turns a piece on open ground | The same scenes | `turn_step` on the root, in degrees (15 on the glijbanen, 90 elsewhere: quarter turns only). |
| How near an end of a long piece on open ground must be to a free end to join it | The same scenes | The root's Joining group: `pull`, in metres (1.5 on the glijbanen, 0 elsewhere: only what you aim at is joined), and `pull_angle`, how far the two ends may face off, in degrees. |
| How a zipline ride feels: catching, hanging, sliding, letting go, the hook | `modules/bouwsels/tokkelbaan.tscn` | The root's Grabbing, Hanging, Sliding and Hook groups (`grab_below`, `grab_reach`, `hang`, `slide_gravity`, `drag`, `release_hop`, `hook_speed`, ...). |
| How hard and how often a launcher throws, its kick | `modules/bouwsels/springplank.tscn` | `launch_speed`, `relaunch_seconds`, `kick_squash`, `kick_seconds`; the `Veer` area is where it fires. |
| How a ladder climbs: taking hold, speeds, the step over the top, letting go | `modules/bouwsels/ladder.tscn` | The root's Climb, Over the top and Letting go groups (`climb_speed`, `descend_speed`, `grab_speed`, `hold_distance`, `over_height`, `release_away`, `regrab_seconds`, ...); the `Klim` area is where a kolver takes hold. |
| How pieces join, and where towers and scenery offer a join | The piece scenes; the tower scenes (`Rand*` on each side of `Vorm`); the house scenes in `sfeer/` (`Deur`) | Move or turn the sockets (`Marker3D` nodes with `aansluiting.gd`; +Z points out) and set their `kind`, `fits`, `twists` and `width`. Any node in the scene tree with such a socket under it offers a join, so a socket in another scene or under any node of a level works the same way. |
| How far a piece stretches to close a gap that almost fits (a row of decks built toward a tower off the grid) | The piece scenes; `rulesets/kaasmarkt.tscn`, node `bouwsels` | The root's Stretching group: `stretch_shorter`, `stretch_longer` (along the line between two opposite sockets), `stretch_aside`, `stretch_rise` (how far the far end may move), in metres; all zero means the kind does not stretch (the vlonder: 1.75, 1, 0.4, 0.4, so from a plank a quarter metre long to a deck of 3 m). `stretch_cut_share`: the model of a stretched piece is cut to measure (`maatwerk.gd`), and a part of it that runs along at least this share of that line (planks, a beam under them) is sawn shorter or goes on with the same planks again, so its paint keeps its scale; a shorter part (a post, a beam across) keeps its size and moves along. On the module, `stretch_angle`: how far the socket it reaches may face off, in degrees. |
| How a glijbaan is drawn out: how short and long, how far it bends, rises and slopes, what a metre costs | `modules/bouwsels/glijbaan.tscn` | The root's Drawing out group: `drawn` (two clicks: its beginning and its end), `draw_step` and `lift_step` (metres its length and the height of its far end go in), `draw_bend` (degrees it may head off from the edge it begins on; its far face turns twice as far, and where two such pieces meet the line kinks by what both head off: 7.5, so 15 at most, like the bocht) and `draw_bend_step`, `cost_by_length` (the share of `cost` that goes with its length). Its range comes from the Stretching group: `stretch_shorter` 6 and `stretch_longer` 8 from the 8 m it is made (2 to 16 m), `stretch_rise` 4, `stretch_slope` 30 (degrees, so a short one does not stand on end). A kind that bends leans to reach a socket, as far as `draw_bend` or the module's `stretch_angle`; its `stretch_aside` then does not count. |
| Which pieces, the grid, reach, how high a piece must cross a road, the refund | `rulesets/kaasmarkt.tscn`, node `bouwsels` | `pieces` (in the order the build menu lists them within a group), `snap_radius`, `grid`, `road_clearance` (metres between the road and the lowest solid part of a piece over it; 3 lets every spirit pass, 100 forbids building over roads), `reach`, `overlap_margin`, `max_pieces`, `refund`. |
| The build wheel's groups and their order, how it steers | `modules/bouwmenu/bouwmenu.tscn` | `wheel_groups` (id, label, picture; the first is on top, then clockwise), `rest_group`, and under Wheel `steer_pixels` (mouse pixels from the middle to the cards), `dead_zone` (the seal, where a twitch chooses nothing), `kinds_from`, `kind_step_deg`, `kind_step_max_deg`, `tap_seconds` (a shorter press puts away what is in hand). A tower or piece joins a group through the `category` on its own scene. The key is the action `bouwmenu_wiel`: `Q` unless the Input Map has it. |
| The build wheel's look and motion | `modules/scherm/bouwwiel.tscn`, `wielvak.tscn` (a card), `wielgroep.tscn` (a group's name) | The root's Size, Colours and Motion groups (`radius`, `caption_gap` for the text block beside it, `needle_short`, `group_alpha`, `open_seconds`, `fan_seconds`, ...), the nodes (`Uitleg` is the text block). |
| The panel that shows what is in hand | `modules/scherm/hand.tscn`, `slagvak.tscn` (another stroke beside it) | The nodes, and on the root `ready_text`, `resting_text`, `too_dear_colour`, `seal_colour`. The ring of a resting club is on `speelbeeld.tscn`, node `Vizier` (`rest_radius`, `rest_colour`). |
| Where the book opens | a `Gildetafel` in the level; `modules/scherm/scherm.tscn` | On the piece `reach`, `reach_height`, the Sign and the Lantern group. On the module, Guild table: `table_opens_book`, `table_visit_ends_seconds`, `table_text`; and `pick_class_at_start`. |
| A class: bonuses, text, look, colour | `modules/ambachten/mepper.tres`, `bouwkundige.tres`, `hardrijder.tres` | `mods`, `look` (a figure from `modules/kolvers/figuren/`), `color`, the texts. Add a class to the `ambachten` list in `ambachten.tscn` and give it a start node in the web. |
| How a figure moves: stride, blends, hip turn, lean, wind-up | `modules/kolvers/figuren/pop.tscn`; `mepper.tscn`, `bouwkundige.tscn` and `hardrijder.tscn` inherit it | The root's properties, and the `Beweging` tree: which clip plays when. All share `figuur_boom.tres`. |
| The movements themselves, and the doll's parts | `art/kolver_pop-NN.crocotile` | The Theatre acts and the prefabs, then publish again. See "A figure that moves". |
| What makes a kolver swing or hammer | `rulesets/kaasmarkt.tscn`, node `kolvers` | `gestures`: a bus event, the key that holds the peer, the gesture. |
| The growth web: nodes, bonuses, what they show on the doll, links, where they stand | `modules/aanwas/groeiweb.tres` | Each node's `mods`, `shows` (a name of `trimmings` or `accents` on `pop.tscn` and an amount), `links`, `position`, `size` and `start_for`. `maak_web.py` beside it lays out a new web from its tables (and overwrites edits). |
| The guild's tree, experience and points | `modules/aanwas/aanwas.tscn` | `gildeknopen` (each with `requires`, `cost`, `unlocks`, `mods`); experience and points under Levels, Experience and Team. |
| The purse: starting coins, picking up, the sweep | `rulesets/kaasmarkt.tscn`, node `schatkist` | `start_coins`, `pickup_radius`, `sweep_rate`. |
| The level | `levels/kaasmarkt.tscn` | Draw the `Pad`, move houses and trees, the `Kaasmarkt` and `Bouwverbod` markers. The scene is the source: `levels/kaasmarkt/maak_baan.py` only wrote its first version, and would lose what was added since. |
| The guild table and the gate back; the banners and pennants | `levels/kaasmarkt.tscn`, nodes `Tocht` and `Feest` | Move them. The table's `reach` is 2.6 m here, so the book stays shut for who builds at the square's west edge. |
| What the team may spend before the first wave | `rulesets/kaasmarkt.tscn` | `start_points` and `start_team_points` on `aanwas`, `start_coins` on `schatkist`. |
| The art direction: the rules, the palette, the hours | `docs/design.md` | Read it before changing anything a player sees. `tools/keur_stijl.py` checks its rules, `tools/toon_sfeer.sh` photographs the levels. |
| The look of a level: sky, sun or moon, mist, colour grade, lens, what drifts in the air | The hour the level instances as `Licht`: `sfeer/ochtend.tscn` (Grauw), `schemer.tscn` (Veenschemer), `nacht.tscn` (Kaasnacht) | The root's groups Sky, Sun, Mist, Grade, Light (`bounce`, `contact_shade`), Lens and Zweefsel; they work live in the editor. Change the scene for every level of that hour, or the `Licht` node in one level for that level only. |
| What every hour shares: shadows, bounce light, how the glow spreads | `sfeer/uur_basis.tscn` | `Lucht` (the Environment), `Zon`, `Grondnevel`. The hour lays its own values over these. |
| The sky's painting: gradient, sun or moon, clouds, stars, the bank of haze on the horizon | The `sky` material of an hour; `sfeer/lucht.gdshader` | The material's parameters. `horizon_haze` and `horizon_haze_height` lay a bank of haze on the horizon; the hour gives it its `haze_colour`, so what is far off fades into the sky. |
| How the ground is painted: grass, hay, earth, mud | A `Veld` in the level | The Colours group: the tones, `hay_amount`, `relief`, `sheen`. |
| How the cobbles are painted | A `Straat` or `Plein` in the level | The stone tones, `stone_warm`, `joint`, `dome`, `damp`, `puddles` (they mirror the lamps), `moss`, `moss_amount`. |
| A lantern's pool of light, the glow and the mist of the spirit gate | `sfeer/lantaarn.tscn`, `sfeer/geestenpoort.tscn` | The `Licht` node. `Nevel` is the mist. |
| How a flame wavers and how its shadows move | Any light with `sfeer/vuurlicht.gd` (the lantern, the kolver's own `Lantaarn` in `modules/kolvers/kolver.tscn`) | `flicker`, `speed`, `sway`, `sway_within`; `housing` names the model that holds the flame, which then throws no shadow in fire light. |
| The flash of light of a hit, a blast or a spirit that appears | `modules/effecten/vonken/*.tscn` | The `Lichtflits` node: its colour, energy and range; `flash_seconds` on the root. |
| The warm light from the windows of a house | `sfeer/huis_klein.tscn`, `huis_scheef.tscn`, `huis_trapgevel.tscn`, `waag.tscn` | The lights under `Ramen`. |
| How the models are painted: how deep the paint's relief is, how dark and wet, how lamps glow | `sfeer/model.gdshader` | The defaults of the groups surface (`relief`, `cavity`, `roughness`, `wet`), grade (`value`, `saturation`), paint (`foot_shade`, `damp_stain`, `facet_variation`) and lamp (`lamp_glow`, `lamp_flicker`). Every model follows. |
| How a model's flat atlas becomes weathered paint | `sfeer/model_materiaal.gd` | The constants at its top: `SCALE` (texels per atlas pixel), `WANDER`, `BLOTCH`, `STREAK`, `SPECK`, `STEEPNESS`. Run `tools/herimporteer_modellen.sh` after a change. |
| How much one placed model differs in tone from the next | A `Model` or `Strooisel` in the level | `variation`. |
| The water | The `Water` piece in the level | Its colours, `clear_depth`, `facet_size`, `wave_height` and `flow`. |
| The screens: play, book (where a class is chosen too), end | `modules/scherm/*.tscn`, `sfeer/papier/thema.tres` | The controls; fonts and colours in the theme. The book's maps are `webkaart.tscn`: node sizes, zoom limits and the colours of held, open and closed nodes. |
| Effects and sounds, and what sets them off | `modules/effecten/effecten.tscn` | The `effects` list: a bus event, a scene from `vonken/`, a sound from `geluid/`. A sound stays out exactly when the music answers the event with a stinger; an event in `stings` needs none. |
| Which track a match plays, and how loud | The `muziek` node in `rulesets/*.tscn` | `track` (the id of one in `tracks`), `volume_db`, `ceiling_db`, `autoplay`. |
| How the music follows the match | `modules/muziek/muziek.tscn` | How far: `flood_share`, `progress_curve`, `leave_every`. How hard: `spirits_full`, `spirit_weight`, `cheese_weight`, `leak_kick`, `rise_seconds`, `fall_seconds`, `memory_seconds`, `memory_share`. Between the waves: `rest_rise_seconds`, `rest_fall_seconds`, `flood_bend` (how far the tempo may bend to land a wave on its bar), `after_match`. `stings`: which bus event sets off which stinger; `rest_stings`: the same, heard only in a lull. With others: `cushion`. |
| A track: its acts, phrases, parts, endings | `modules/muziek/stukken/*.tres` | See "The music". |
| An instrument of the music | `modules/muziek/klanken/*.tres` | Its samples and their notes, the oscillator, envelope, filter and dirt, and in Mix `gain`, `pan`, `reverb`, `delay`, `pump`, `voices`. |
| The music room: its made-up matches, its words and layout | `modules/muziekkamer/wedstrijden/*.tres`, `modules/muziekkamer/muziekkamer.tscn` | A match: `seconds`, `waves`, `won`, and the curves `spirits` and `leaks` over its length. |
| The score in the music room | `modules/muziekkamer/muziekkamer.tscn`, node `%Partituur` | `staves` (each a `Notenbalk`: its name, clef, ink, `instruments`, and where drums stand), the sizes, the ink, `unsteady` and the blots, the words. The signs are the font Veennoten: a part of Bravura under the OFL, see `sfeer/papier/letters/OFL-Veennoten.txt`. |

For the park, De Warande (chapter 2):

| To change | Open | And edit |
| --- | --- | --- |
| The waves of the chapter | `rulesets/warande.tscn`, node `golven` | The `waves` list, kept in this scene; `difficulty` for the whole chapter. |
| What the team may spend before the first wave | `rulesets/warande.tscn` | `start_coins` on `schatkist`, `start_points` and `start_team_points` on `aanwas`. |
| The guild table and the gate back | `levels/warande.tscn`, node `Tocht` | Move them. |
| The lane | `levels/warande.tscn`, `Laan/Pad` | Draw the curve. Keep about 12 m between stretches that run side by side, so a tower between them reaches both. Where the lane meets the stream, move a `Bruggen/Brug*` along: the lawn makes no dam (`dam_under_roads` is off). |
| The stream and the pond | `Grond/BeekIn`, `Vijver`, `BeekUit` | Their curves, `width`, `depth`, `bank`. A bank under 50 degrees can be walked out of. |
| Where the ground is bog | `Grond/VijverMoeras`, `Grond/Rietland` | Two boggy fields 3 cm above the lawn: move, turn or size them. The rest of the park is firm. |
| Trees, hedges, lanterns, benches, reed | `Groen`, `Tuin`, `Lantaarns` | Move them. `RietVijver*` stands sunk with its `water_margin` at -1, so it grows in the water. |
| The dusk: sky, sun, mist, colour | `sfeer/schemer.tscn` | An hour, as `sfeer/ochtend.tscn`. |
| The light of the pavilion | `sfeer/koepel.tscn` | The lights under `Ramen`. |

`levels/warande/maak_baan.py` wrote the first version of the level; running it
again overwrites edits made in the editor. The park's own models are `koepel`,
`parkbrug` (a level bridge for a lane), `parkbank`, `heg`, `standbeeld`,
`fontein` and `riet`.

A property changed on a module inside a ruleset scene is kept in that ruleset
only; the module's own scene holds the defaults.

**While the game runs** (started from the editor), changes sync to it when
Debug, Synchronize Scene Changes is on: move a house or change a stroke's
loft in the editor and the running game follows. The Remote tab of the scene
dock does the same for anything, without saving. Properties marked "read
once" in their tooltip apply from the next match. Nodes added while running
may need a restart to show.

### Movement

Kolvers move with [SUCC](https://bearlikelion.github.io/SUCC/) 0.2.0 (MIT), a
Quake and Source style controller: bunnyhopping, air strafing, surfing on steep
slopes, stairs and crouch-jumping. `kolver.gd` extends it and feeds it from the
brain and our own network streams.

`kolver_loop.tres` is our tuning. To try another feel, put a preset from
`addons/SUCC/resources/` (Quake, Half-Life, Quake 2, Half-Life 2, SurfsUp) in
the `config` property of `kolver.tscn`. The presets put the camera at 2 m; set
`third_person_distance` for more. The mouse settings in a config do nothing
here; use `mouse_sensitivity` on the `kolvers` module.

**The controller.** `pad_turn_speed`, `pad_tilt_speed`, `pad_curve`,
`pad_dead_zone` and `pad_invert_y` are on the `kolvers` module, `stick_from` of
the build wheel on `bouwmenu`. A module gives its actions a button with
`ensure_pad` and a stick with `ensure_stick` (`core/input_util.gd`), unless the
Input Map has a controller button for that action already. Bind a trigger as the
button `Pad.TRIGGER_LEFT` or `Pad.TRIGGER_RIGHT`: `core/pad.gd` makes one clean
press of its many events. `Pad.word(action, key)` names the control on screen.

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

`kolver.gd` derives its config in one place, from the base tuning, the bonuses
(`loop.snelheid`, `loop.sprong`, `loop.dras`) and the ground. It scales
`stop_speed` with the bog too: below it Quake friction takes a fixed bite each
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
carrier with `carry_local`. While carried, SUCC rests, the kolver goes where
the carrier says and stops at anything solid, and other peers see it in the
air.
The bouwsels module decides when: a kolver in the air catches a rope on its
way up from as far as `grab_below` under it, otherwise only when its hands
pass the rope, and `modules/bouwsels/rit.gd` carries it. A launcher fires
when the local kolver is in its `Veer` area, once per `relaunch_seconds`. A
kolver in a ladder's `Klim` area takes hold when it walks toward the ladder
(at least `grab_speed`, slow enough for the bog) or is in the air looking at
it, and `modules/bouwsels/klim.gd` carries it along the ladders hung in one
column, with no gravity. A ladder has no solid collision, so its `Klim` area
lies on the WORLD layer for X to find it. A trap is only a sloped slab under
its steps (26.6 degrees, a walkable floor for SUCC), so it needs no code.

Do not edit `addons/SUCC/`, so it can be replaced by a newer release. Its demo
folder is left out. `kolver.gd` overrides three of its internals and, while
carried, clears its floor contact and keeps its view blending, each marked
with the reason; run the movement tests after an update.

### Building a level

A level is a scene whose root has the `Baan` script. Make a new one by
duplicating `levels/proefbaan.tscn`, or start empty and add nodes from the
Create Node dialog:

| Piece | What it is |
| --- | --- |
| `Blok` | One box: ground, wall, dike, ramp, kerb. `solid` off makes it paint. |
| `Huis` | Walls, a stepped gable and lit windows on its +X side. |
| `Toren` | A hollow tower with a door on its +Z side. |
| `Model` | A model made in Crocotile, from `modellen/`. `solid` off lets things through. |
| `Startplek` | Where a kolver appears. Up to six, used in tree order. |
| `Kegelveld` | A block of pins; shows ghost pins in the editor. |
| `Pad` | The road the spirits take: a Path3D with a `width`, drawn on the ground. No tower stands on it; build pieces may cross high above it. |
| `Kaasmarkt` | Where the road ends: the cheeses on it are the team's lives. |
| `Gildetafel` | The guild table with the guild's book: in a level that has one the book opens there and nowhere else. Put it near the start places, its +Z side toward the reader. `reach` is how near a kolver must stand; a yellow disc shows it in the editor. |
| `Bouwverbod` | A circle where no tower may be built. Decks and other pieces may, unless `forbids_pieces` is on. |
| `Aanleg` | A row of spots where a build piece may stand: the start of a way out from a quay, a platform, a jetty. Its +Z points away from the firm side; `length` and `spacing` set the row. Shows yellow dots in the editor. |
| `Veld` | The ground: grass that wears to earth beside every `Pad` and sinks along every `Sloot`. `boggy` makes it a bog that holds a kolver fast, under a low, glowing mist (the Mist group) that stops at firm pieces and open water. |
| `Sloot`, `Water` | A stream or ditch drawn like a road, and the sheet of water that fills it. |
| `Straat`, `Plein` | Cobbles along a `Pad`, and a cobbled square. Paint only. `firm` makes a boggy `Veld` under them firm: on for a `Plein`, off for a `Straat`. A `Plein` with `build_from_edges` on offers a row of spots just inside each edge, like an `Aanleg` (`spot_spacing`, `spot_inset`). |
| `Tochtpoort` | A gate to a chapter of the campaign, or back to the hub when `chapter` is empty. Its +Z is the side you come from. Shows its sign and its doorway in the editor. |
| `Kroniek` | A board that shows the campaign's story. |
| `Strooisel` | Strews one model over a circle: grass, flowers, bushes. Keeps off roads and water. |

The box pieces build themselves from their properties, for blocking out.
Anything else Godot offers can go in a level too:
lights, a WorldEnvironment, CSG, your own scenes. Things on physics layer
`world` are solid for kolvers and balls.

A new kind of piece is a `@tool` script in `bouwdoos/` that builds itself with
`bouwdoos/kit.gd`; `blok.gd` is the shortest example. A new kind of marker is
a node that adds itself to a group; a module finds it with
`arena.markers(group)`.

### A campaign

A campaign (a *veldtocht*) is a hub, a row of chapters and a story. The hub
and every chapter are ordinary rulesets, and the module `veldtocht` takes the
whole session from one to the other. Everything is made in the editor:

1. **A chapter.** Make a ruleset with the module
   `modules/veldtocht/veldtocht.tscn` in it and the campaign's file in its
   `campaign`. Without that module nobody would come back, so the gate stays
   shut. A chapter is won or lost when its waves are (`waves.phase`).
2. **Its place in the story.** Open the campaign (`veldtochten/*.tres`), add a
   `Hoofdstuk` to `chapters` and fill in its `id`, `title`, `place`, `ruleset`,
   what it `requires` (ids of chapters to win first) and its texts. While the
   ruleset does not exist yet the gate says that the road is not built.
3. **A gate.** Put a `Tochtpoort` in the hub's level and pick the chapter in
   its inspector. Put one with an empty `chapter` in the chapter's own level:
   that one leads back. Keep it out of the way of the balls people play with.
4. **A new campaign.** Make a new resource of type `Veldtocht` in
   `veldtochten/`, set its `id` and `hub`, and give the hub's `veldtocht` node
   and those of the chapters that file.

The host keeps the progress: which chapters are won, and with how many cheeses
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
2. Run `tools/publish_model.sh NAME`. It checks the newest revision and writes
   `modellen/NAME.glb`, with every Theatre act of the model baked in as an
   animation of that name. Name acts after `NAME` to bake only those.
3. Put a `Model` piece in a level and pick the `.glb`.

`tools/toon_model.sh NAME` photographs a published model in the game's light
beside a 1.8 m post, to check its size and colours. `tools/maak_plaatje.sh
NAME` renders its picture for the screens into `modellen/plaatjes/`;
`tools/maak_plaatjes.sh` holds how each picture was made and renders them all
again.
`tools/maak_geluid.py` makes the sounds in `modules/effecten/geluid/`.
`tools/verzin_plaatje.sh OUT.png "PROMPT"` makes a picture from a prompt with a
local image model, for textures and the interface. It adds no style of its own.

### The look

`docs/design.md` is the art direction, het Zwarte Veen: a grim marsh town of
old Holland in the dark, low-poly and painted in coarse grains, lit by fire
and moon with the light of a game of today. It has the rules, the palette
(`sfeer/palet.gd` in code) and photographs of the look in `docs/stijl/`. Three things
carry it.

**The hour.** A level instances one hour from `sfeer/` as its node `Licht`:
`ochtend.tscn` (Grauw, a grey day), `schemer.tscn` (Veenschemer, dusk over
the bog) or `nacht.tscn` (Kaasnacht, moon and lamps).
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
`tools/herimporteer_modellen.sh` after changing `model_materiaal.gd`, and
after pulling such a change. Shapes are low-poly and never voxels: round
things are turned (`lathe`), and `tools/keur_stijl.py` counts the stair faces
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

`tools/keur_stijl.py` checks what a program can check of the art direction.
`tools/toon_sfeer.sh` photographs the levels into one sheet;
`UUR=nacht tools/toon_sfeer.sh` shows them in another hour.
`tools/toon_model.sh NAME` photographs one model by moon and fire, and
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
  (`BUDGET=6000 tools/publish_model.sh kolver_pop`; no doll shows every part
  at once), name it in `trimmings` of `pop.tscn` and put that name in the
  `shows` of a node, in `groeiweb.tres` or in the tables of `maak_web.py`.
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
2. `tools/publish_model.sh hoed_NAME`, then `tools/maak_plaatje.sh hoed_NAME`
   for its picture.
3. Copy a `.tres` in `modules/hoeden/`, set `id`, `label`, `model` and
   `icon`, and add it to `hoeden` in `hoeden.tscn`.

A class's picture is a doll whose player took the class's whole arm of the
web: `tools/maak_plaatjes.sh` names the nodes (`NODES`).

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
  `spirits_full`, the share of the cheese lost, a kick for every thief that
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
comes or is beaten, stolen cheese, a level, an unlock, the end. The service's
`answers(event, data)` tells whether the music answers an event at this moment.

`springtij` starts with a single wordless voice singing *Belle qui tiens ma
vie*, a secular love song from [Arbeau’s 1589 dance manual](https://www.loc.gov/item/55003658/).
The score in `tools/schrijf_stukken.gd` transcribes the four voices and drum
rhythm from [Peter Chubb’s public-domain MIDI](https://www.mutopiaproject.org/cgibin/piece-info.cgi?id=1)
([local copy](tools/muziek/belle.mid)). The upper three voices sing an octave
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
sliders Voortgang, Druk and Rust are the three numbers; otherwise one of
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
godot --headless --path . -- --solo --ruleset=res://tests/kaasmarkt_kaal.tscn \
  --level=res://tests/kaasmarkt_baan.tscn --muziek-zonder-beeld \
  --with=muziek:res://modules/muziek/muziek.tscn \
  --with=opname:res://tests/muziek_opname_module.gd \
  --muziek=zomeravond --muziek-opname=/tmp/zomeravond.wav
```

records a track to a WAV, with beside it a `.json` that says what played in
every bar. `--muziek-plan=0.1:0.2:8,0.5:0.9:8` is the walk it takes: progress,
pressure and bars per step (a fourth number is the rest); without it, every
act calm, half and hard. `--muziek-getij=3:22:20` records a told match
instead: three waves, floods of 22 seconds and ebbs of 20 with their clock,
so the cadences, the lulls and the run-ups are in it, and the `.json` says
when each flood began. Its `seconds` (of sound) beside `wall` (of the clock
on the wall) show how far the sound ran behind in a run without a sound card.

The instruments are `modules/muziek/klanken/*.tres`. The classical ones play
samples in `klanken/monsters/`, cut from the FluidR3 soundfont (MIT, see
`HERKOMST.md` there); the machine's drums are made by the same script (the
ones with a pitch at an E, which `--check` measures), and its basses are the
engine's oscillator. The lute is the soundfont's nylon guitar with two
strings to a course. The heavy guitars are whole power chords of its clean
guitar, played through an amplifier that the script writes out (a chord only
growls when its notes distort together), twice, for left and right; the toms
are each tuned to the note they ring at and played as notes of the chord, so
a fill is in tune. `tools/maak_klanken.py` makes the
samples again (it needs `fluidsynth` and the soundfont; `--check` measures
their tuning and loops) and `tools/schrijf_klanken.gd` the instruments from
them. The engine reads a sample only as 16-bit PCM, mono: the script writes
the `.import` that keeps Godot from compressing them.

Godot loads the native Slarp conductor from `addons/slarp-music/`.
The browser music room compiles the same Slarp sources to WebAssembly.
Each performance owns its own state. The conductor chooses phrases and active
parts, tracks the wave clock and computes note timing and velocity. Godot
reads the track resources, queues notes, draws the score and sends the
host's bar decisions to the guests. The desktop libraries are included.
See [tools/muziek](tools/muziek/README.md) to rebuild it and compare both players.

The engine is barelymusician 0.8.5 (MIT), in `addons/barelymusician/`;
`HERKOMST.md` there says where each file comes from. It was chosen for its
clock: notes land on the sample they were written for, also while the tempo
moves. Only `modules/muziek/orkest.gd` talks to it. The Linux and macOS
libraries include a patch for a crash when Godot closes. To rebuild on a
Mac with the Xcode Command Line Tools and CMake, run
`tools/bouw_barelymusician.sh macos`. Without the addon the game runs, silent.

## Layout

```
core/        the kernel: small, and meant to stay small
  boot.gd      entry point: arguments, menu, session, match
  match.gd     root script of a ruleset scene; runs the modules' lifecycle
  module.gd    base class of every module
  context.gd   what a module is handed: net, bus, services
  bus.gd       local events between modules
  net/         session, named events, state streams, replicated sets,
			   host-simulated bodies mirrored on clients
  shell/       the menu, its theme and the view behind it
addons/SUCC/ the movement controller, unmodified
addons/slarp-music/  the native Slarp conductor
addons/barelymusician/  the engine the music plays on, with its binaries
bouwdoos/    the building kit: pieces and markers for levels
levels/      level scenes
art/         Crocotile sources, numbered revisions
docs/        the art direction (design.md) with its target pictures; ideas
modellen/    models the game loads, made from art/ by tools/
veldtochten/ campaigns: a story, its chapters and the hub
sfeer/       the look: the hours (sky, sun, mist, grade, lens), the
			 material of the models, the palette, props that give light;
			 papier/ is the look of all text
modules/     gameplay: every folder can be deleted or replaced
  arena/       opens the level on every peer
  kolvers/     player bodies and movement; figuren/ are the dolls that move
  ballen/      balls
  kegels/      pins, standing in for enemies
  slag/        the stroke, and the path a ball will take while winding up
  knal/        the blast
  hud/         debug overlay (F3 in the cheese market)
  waarden/     bonuses by name, per player and for the team ("mods")
  ambachten/   the classes: Mepper, Bouwkundige and Hardrijder
  aanwas/      experience, levels, the growth web and the guild's tree
  hoeden/      the silly hats players are told apart by, and their faces
  schatkist/   the team's purse and the coins on the road
  geesten/     the spirits: kinds, walking the road, being hit
  golven/      the waves, the cheeses, winning and losing
  torens/      towers: placing, building, shooting, selling
  bouwsels/    pieces to build out with: decks, ramps, ziplines, launchers, stairs, ladders
  bouwmenu/    choosing what to build: the groups and the build wheel
  effecten/    what you see and hear when something happens
  muziek/      the music, written while it plays; stukken/ are the tracks,
			   klanken/ the instruments and their samples
  muziekkamer/ the music room: a sheet to play with the music, off the menu
  scherm/      the screens of the cheese market
  veldtocht/   the campaign: gates, the countdown, progress, the story
rulesets/    ruleset scenes: which modules make up a match
tests/       modules that test and inspect, added with --with
tools/       publishing models, pictures and sounds; checking the look;
			 writing tracks and instruments, building the music engine
```

## The installers

```sh
tools/maak_installer.sh            # both
tools/maak_installer.sh windows    # build/Colvekerels-VERSION-setup.exe
tools/maak_installer.sh arch       # build/colvekerels-VERSION-1-x86_64.pkg.tar.zst
```

One command, from a clean clone. It needs Godot 4.8 (the official build),
`curl`, `unzip` and docker (for Windows alone, `makensis` 3 does too). On a Mac
it also needs GNU find and coreutils first on `PATH`, as for the tests.

The first time it downloads Godot's export templates (1.3 GB), checks them
against the published SHA512 sums and keeps the two it needs (180 MB) in
`~/.cache/colvekerels-installer`. Your own Godot settings and templates stay as
they are.

- **Version**: `config/version` in `project.godot`. The game, the setup
  program, the package and the file names all take it from there; raise it for
  a release.
- **What goes in**: the presets `Windows` and `Linux` in `export_presets.cfg` take every
  resource except `tests/`, `tools/`, `art/`, `mood/` and `docs/`. A file that
  is no Godot resource (a `.txt`, say) stays out unless `include_filter` names it.
- **Licences**: `tools/installer/bijlagen.gd` lists whose work is in the game
  and writes the folder `licenties`. Add a line for a new font, sound or addon.
- **Leave `editor/export/convert_text_resources_to_binary` off** (in
  `project.godot`). On, Godot 4.8 drops values from resources without a word:
  packed arrays declared as `= []` came out empty in the export, among them
  the links of the skill web, the filters of the effects and the notes of the
  music. The script refuses to export with it on.

### Windows

The setup program speaks Dutch, or English on an English Windows. It installs
for one user without administrator rights, puts a shortcut in the Start menu
(and on the desktop when asked) and an entry in Apps, and replaces an older
version. Uninstalling keeps the player's progress, hat and settings
(`%APPDATA%\Godot\app_userdata\Colvekerels`) unless they tick the box to erase
them. Silent: `setup.exe /S`, and `Verwijderen.exe /S`.

- **Not signed**: Windows SmartScreen warns about an unknown publisher; choose
  "More info", then "Run anyway".
- **Hosting**: the setup program does not touch the firewall. A host needs UDP
  port 24565 open. Windows asks the first time you open a session: allow it
  for private networks. To play over the internet, forward that port in the
  router. Who only joins needs none of this.
- **Tried under wine only**, not on a real Windows.

### Arch Linux

```sh
sudo pacman -U colvekerels-VERSION-1-x86_64.pkg.tar.zst
```

The game is then in the menu, and `colvekerels` starts it; `sudo pacman -R
colvekerels` takes it away. Progress, hat and settings are in
`~/.local/share/godot/app_userdata/Colvekerels`, the same place as when the
game runs from source, and stay. The recipe is `tools/installer/arch/PKGBUILD`.
It needs an up to date Arch: the music library asks for glibc 2.43. The
package is not signed, and a host opens UDP port 24565 in the firewall by hand.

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
name and swap it into the ruleset. To try a variant next to the original,
make an inherited scene of `rulesets/speelgoed.tscn`, change what differs,
and press F6 on it (or run with `--ruleset=NAME`). To add a system to a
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

ctx.travel("kaasmarkt")                        # the host takes everyone to another ruleset
ctx.leave()                                    # this peer goes back to the start menu
ctx.session                                    # what outlives a match, on this peer

ctx.net.is_host()
ctx.net.on_event(&"slag:strike", handler)      # handler(sender_id, data)
ctx.net.send_to_host(&"slag:strike", data)     # any peer asks the host
ctx.net.on_host_event(&"slag:struck", handler) # only the host tells this: a client who sends it is not heard
ctx.net.broadcast(&"slag:struck", data)        # the host tells everyone
ctx.net.stream_down(name, hz, encode, decode)  # host to clients, unreliable
ctx.net.stream_up(name, hz, encode, decode)    # client to host, unreliable
ctx.net.create_set(name, on_spawn, on_despawn) # host-owned things on all peers
```

`core/net/synced_bodies.gd` wraps a set and a stream for the common case of
rigid bodies that the host simulates and clients see: give it one factory
that instantiates a scene. On clients the same scene is frozen and moved.

`ctx.travel(ruleset)` ends the match and starts one with another ruleset (a
name from `rulesets/` or a path) for the whole session. Only the host can; it
returns false when it cannot (a client, no such scene, or a journey already
begun). The connections stay and every module is made anew. What must outlive
the match goes in `ctx.session`, a Dictionary that lasts until the session is
left. Each peer has its own and nothing in it is sent, so send what others must
know. Use one key per module (`ctx.session["ambachten"]`), and keep plain values
in it: nodes and resources of a match are gone after it.

Modules set up and start in the order they have in the ruleset scene.

### Contracts in the speelgoed ruleset

| Service | Provided by | Offers |
| --- | --- | --- |
| `arena` | arena | `spawn_point(index)`, `markers(group)`, `open(path)` |
| `kolvers` | kolvers | `local_kolver()`, `position_of(peer)`, `eye_of(peer)`, `local_aim()`, `launch_local(change, cancel_fall)`, `carry_local(carrier)`, `release_local(carrier)`, `carried_local()`, `on_bog_local()`, `set_local_brain(brain)`, `kolver_count()`, `peer_ids()`, `set_look(peer, scene)`, `set_traits(peer, traits)` (level, face, hat: what a doll shows), `mirror_local(on)` (the local figure faces its own camera), `gesture(peer, name)`, `set_local_zoom(times)`, `local_zoom()` |
| `balls` | ballen | `spawn_ball(pos, vel, kind, spin)`, `strike_ball(id, vel, spin)`, `nearest_ball(pos, radius)`, `ball_position(id)`, `ball_velocity(id)`, `remove_ball(id)`, `ball_ids()`, `ball_count()`, `deflect_ball(id, velocity)` (a spirit turns it; the stroke goes on), `ball_in_play(id)`, `ball_flown(id)` and `ball_rolled(id)` (metres since the stroke), `ball_speed(id)` (m/s, as this peer saw it), `set_heat(id, heat)`, `ball_heat(id)`. A struck ball is live until it first touches something solid. |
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

### Contracts in the kaasmarkt ruleset

The cheese market adds these. The header of each module's script is the full
contract: its service, bus events, net names and the bonuses it reads.

| Service | Provided by | Offers, in short |
| --- | --- | --- |
| `mods` | waarden | `total(owner, key)`, `set_source(owner, source, values)`; owner 0 is the team |
| `classes` | ambachten | `kinds()` (Mepper, Bouwkundige, Hardrijder), `class_of(peer)`, `request_class(kind)`, `can_change()` |
| `progress` | aanwas | `level(peer)`, `points(peer)`, `web_nodes(peer)`, `request_web_node(id)`, `team_nodes()`, `request_team_node(id)`, `unlocked(id)` (a tower or building piece) |
| `hats` | hoeden | `kinds()` (each with who wears it), `hat_of(peer)`, `face_of(peer)`, `request_hat(id)`, `request_face(face)` |
| `treasury` | schatkist | `coins()`, `add(amount)`, `spend(amount)`, `drop(pos, amount)`, `pickups()` |
| `mobs` | geesten | `spawn(kind, lane, hp_scale)`, `ids()`, `position_of(id)`, `progress_of(id)`, `in_range(center, radius)`, `damage(...)`, `push(...)`, `pull(center, radius, metres, by)`, `slow(...)` |
| `waves` | golven | `phase()`, `wave()`, `preview()`, `cheeses()`, `request_next()`, `request_restart()` |
| `towers` | torens | `kinds()`, `can_place(kind, pos, yaw)`, `snap(kind, aim)`, `request_build(kind, pos, yaw)`, `request_sell(id)`, `info(id)` |
| `structures` | bouwsels | `kinds()`, `select(kind)`, `snap(kind, aim)` (with the `rek` a stretched piece gets), `begin(kind, aim)` and `draw(kind, from, aim, lift)` (a drawn kind: where it begins, and drawn out from there), `placing()` (what the ghost shows now), `hand_keys()`, `join(own, aim)`, `can_place(kind, xf, xf2, rek)`, `request_build(kind, xf, xf2, rek)`, `request_remove(id)`, `info(id)`, `line(id)`, `riding()`, `hint()` |
| `campaign` | veldtocht | `in_hub()`, `current()`, `chapters()` (each with its state, the line on its gate and the best result), `story()`, `countdown()` (`{}` when nobody is leaving), `request_start(chapter)`, `request_return()`, `request_cancel()` |
| `music` | muziek | `available()`, `track_list()`, `play(id)`, `stop()`, `finish(won)`, `sting(id)`, `state()` (act, phrase, bar, beat, tempo, chord, both axes, the rest, whether it is a lull or a run-up, the parts), `set_manual(on)`, `set_progress(0..1)`, `set_pressure(0..1)`, `set_rest(0..1)`, `instruments()`, `audition(id, midi)`, `mute_part(index, muted)`, and for drawing the music `set_score(on)`, `score()` (the notes of the bar that plays), `heard()` (bars since the start) |
| `buildmenu` | bouwmenu | `groups()` (each with its kinds, their keys, price and lock), `state()` (build wheel open, the group it opens on, what is pointed at, what letting go does), `pick(id)` (`""` puts away), `pick_slot(slot)` (only while it is open), `selected()`, `wheel_open()`, `open_wheel()`, `steer(delta)`, `close_wheel()`, `release_wheel()`, `wheel_key()`, `key_of(id)` |

The modules meet on the bus: `mob.spawned`, `mob.hit`,
`mob.struck` (a ball hit it: which stroke, how far flown and rolled), `mob.died`,
`mob.leaked`, `mob.pushed`, `mob.impact`, `waves.phase`, `waves.cleared`, `waves.cheese`,
`match.reset`, `tower.built`, `tower.ready`, `tower.fired`, `tower.sold`,
`structure.built`, `structure.removed`, `structure.grabbed`, `structure.released`, `structure.launched`, `treasury.changed`, `treasury.picked`, `class.changed`, `hat.changed`, `progress.levelup`,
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

Level groups: `pad` (`Pad`), `kaasmarkt` (`Kaasmarkt`), `bouwverbod`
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
ends (`passen.gd`, `warp()`: its sockets, its hull and its model take the same
shape, the model sawn askew), and the host holds it to `bent_within()`.

The two build modes, towers and pieces, leave each other on the bus: picking
one sends `towers.mode` or `structures.mode` with a kind, and the other steps
out. Neither has keys for choosing a kind: the bouwmenu module reads both
lists of kinds, sorts them into its groups by `category` and calls `select`.
A kind whose category no group has is listed under the rest group, with a
warning in the log. Without bouwmenu nothing can be chosen by hand; without
towers or structures the build wheel shows what is left.

`world.blast` shows the pattern for anything that touches several systems:
knal owns no bodies. It announces the blast, and each module moves what it has
authority over: kolvers launches the local kolver, ballen pushes the balls.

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

Every peer must have the same scenes. Live edits from the editor reach only
the game that editor started.

Movement is trusted from the client. That is right for co-op among friends and
would have to change for anything competitive.

## Tests

On macOS the test runner needs Bash 5, GNU find, GNU coreutils and flock.
With Homebrew, run these commands before the tests in the same shell.

```sh
brew install bash findutils coreutils flock
export PATH="$(brew --prefix findutils)/libexec/gnubin:$(brew --prefix coreutils)/libexec/gnubin:$PATH"
```

```sh
GODOT=/path/to/godot tests/alles.sh             # every test, side by side
GODOT=/path/to/godot tests/alles.sh loop smoke  # only the tests named
GODOT=/path/to/godot tests/tweemaal.sh          # twice, and compare the logs
```

`tests/alles.sh` runs every test and prints one line per test. The suite
takes about half a minute, because no test waits for the wall clock (but
`muziekkamer` and `muziek_net`, which play real music and so take most of
that):

- Every test runs with `--fixed-fps 60`. Godot then steps the game one tick
  per frame, as fast as the machine computes it. So the game must time
  things with `core/clock.gd`, never with `Time.get_ticks_msec()`.
- `--seed=1` gives the same random numbers every run.
- The peers of a network test take turns, so they stay on the same tick.
  `tests/net.sh` starts them with `--lockstep`; `core/net/lockstep.gd` says
  how the turns go.
- `tests/thuis` holds the settings for test runs: one worker thread and no
  log file. `project.godot` reads `user://override.cfg`, and the test
  scripts make `tests/thuis` the home of `user://`.

A test therefore plays the same way every time, however busy the machine
is. `tests/tweemaal.sh` checks that: it runs the tests twice and compares
the logs. Leave `--fixed-fps 60` off a command below to watch the same test
play in real time.

```sh
GODOT=/path/to/godot tests/smoke.sh
```

Starts a headless host, a client that walks, bowls a ball into the pins,
drives a second one down the lane and blast-jumps, and a client that joins
afterwards. It passes when all three agree on where everything ended up. It
plays on its own frozen level, `tests/smoke_baan.tscn`, so the real levels
can change freely.

```sh
godot --headless --fixed-fps 60 --path . -- --solo --ruleset=speelgoed --with=loop:res://tests/loop_module.gd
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

Saves one screenshot (of the proefbaan, or of the `--ruleset` you add) and quits; see `tests/shot_module.gd` for the options.

The cheese market's modules each have a test that adds the module to a bare
ruleset (`tests/kaasmarkt_kaal.tscn`, on the frozen level
`tests/kaasmarkt_baan.tscn`). The command is at the top of each file. Their
expectations follow the scenes' numbers, so tuning does not break them.

- One module each: `geesten_module.gd`, `golven_module.gd`,
  `schatkist_module.gd`, `torens_module.gd`, `bouwsels_module.gd`,
  `bouwmenu_module.gd`, `ambachten_module.gd`, `aanwas_module.gd`,
  `aanwas_boog_module.gd`, `effecten_module.gd` and `baan_module.gd`.
- `scherm_nep.gd`: the screens through every state, with stand-ins; in a window
  it also takes pictures.
- `gildetafel_module.gd`: where the book opens.
- `pop_module.gd`: a doll takes shape with the nodes its player takes, wears
  the hat and takes the face.
- `inslag_module.gd`: the impact of a struck ball.
- `slag_module.gd`: the cooldown, what each stroke does, keys 1 to 3, on
  `speelgoed`.
- `ritten_module.gd`: riding a zipline and being thrown by a launcher, with
  measured speeds and heights.
- `warande_module.gd`: the park level's lane, bridges and start, and that
  towers have room between the bends.

Over the network:

- `geesten_net.sh`, `golven_net.sh`, `torens_net.sh`, `bouwsels_net.sh` and
  `aanwas_net.sh` run a host, a client and a late joiner for one module each.
- `ritten_net.sh` has a host and a client that each must see the other's grab,
  release and launch.
- `hoeden_net.sh` has a host, a client and one that joins when the client has
  left, with the client's file: no two wear the same hat, every doll shows its
  player's hat, face and growth on every peer, a hat that is worn is refused,
  and a choice comes back from the file.
- `hoeden_reis_net.sh` takes three players on a journey and checks that
  everybody still wears the same.

```sh
godot --headless --fixed-fps 60 --path . -- --solo --ruleset=kaasmarkt --level=res://tests/kaasmarkt_baan.tscn --with=figuur:res://tests/figuur_module.gd
GODOT=/path/to/godot tests/figuur_net.sh
```

The first checks that the classes' figures have their clips and follow the
kolver: standing, running, sideways, backwards, in the air, crouched, winding
up, striking and gestures. The second runs a host and a client that each must
see the other's figure do it. `tests/figuur_shot.gd` saves a picture of every
movement, to check by eye.

```sh
GODOT=/path/to/godot tests/kaasmarkt_net.sh
```

The whole cheese market over the network: a bot plays on a headless host, one
client joins and picks the other class, one joins late. It passes when all
three see the same wave, cheeses, coins, towers and classes at the same
moments.

`tests/reis_net.sh` takes a host, a client and a late joiner through several
journeys and checks that no packet of one match reaches another.
`tests/veldtocht_module.gd` plays a small campaign alone: shut gates, a ball
through a gate, calling a journey off, winning, losing, the save file.
`tests/veldtocht_net.sh` does it with three peers, which must see the same
campaign at the same moments. `tests/alles.sh` runs all three.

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

`--muziek-verslag=FILE` writes what it counted. Three more run the real engine:

- `tests/muziekkamer_module.gd` presses the buttons of the music room while it
  plays, so it takes the seconds it takes (about 25). `--muziekkamer-stil`
  tries the room with nothing to play on, and in a window
  `--muziekkamer-shots=DIR` takes pictures.
- `tests/muziek_net.sh` lets a host, a client and a late joiner play and
  compares the bars they played, once with a host that hears the music and once
  with a silent one. It takes about 27 seconds. On a very busy machine it can
  fail, because bars then arrive late; run it alone to be sure.
- `tests/muziek_opname_module.gd` is not a test: it records a track (see "The
  music").

None of them can hear. How a track sounds is judged in the music room.

```sh
godot --headless --fixed-fps 60 --path . -- --solo --ruleset=kaasmarkt --veldtocht-terug=0 --with=speel:res://tests/speel_module.gd
```

A bot plays a whole match and prints how each wave went: for checking that
the systems hold together, and for balancing. It can play towers only
(`--speel-slaan=0`), balls only (`--speel-torens=0`), any class, better or
worse aim, with or without picking up coins; `--golven-difficulty=1.5` tries
a harder match without editing a scene. `--speel-tempo=8` is quicker but coarse
(a ball moves metres per tick), so judge the balance without it. See the top of
the file.

## Not there yet

- No internet play without port forwarding or a VPN. `core/net/transport.gd`
  is where a relay or Steam transport goes.
- No host migration: when the host leaves, the session ends.
- The cheese market is balanced with the bot only, which aims and builds
  better than a new player. With it, towers alone lose as a Mepper, balls
  alone lose, and both together win; a Bouwkundige can still win on towers alone.
  `difficulty` on the `golven` node is the first thing to turn.
- The sounds are synthesised placeholders.
- The tracks were written and measured (levels, timing, which parts play
  when), not heard: nobody has listened to them yet. The tremolo strings,
  the thin top of the harp, the made drums and the amplifier of the heavy
  guitars are the first to check by ear, in the music room; so are the
  lulls, their cadences and run-ups, and the piece of the hub.
- A wave lands on its bar when the ebb is ten bars or longer (the 25 seconds
  of the cheese market are). In a shorter ebb the tempo cannot bend enough
  and the wave comes up to a third of a bar off.
- The Windows music library is the upstream release without the shutdown
  patch. Under wine it closes cleanly. Should it crash on a real
  Windows, `tools/bouw_barelymusician.sh windows` builds a patched one.
- The game's icon is still Godot's own (`icon.svg`).
- The figures' movements were judged from pictures, not from playing. The
  box figure of the speelgoed ruleset does not move its limbs.
- A zipline rider keeps the figure's in-the-air pose; there is no hanging
  pose, so the strap to the rope ends above the head, not in the hands.
- The look was tuned from pictures on one machine (RTX 4070). Its cost on a
  weaker one is not measured. SDFGI on `Lucht` is the first thing to turn
  off, then the volumetric fog. The test levels keep their own plain light.
- Sun shafts read best from above and toward the sun. From eye height they
  are a soft glow.
- Everything in the [ideas document](docs/rough-ideas.md) past the two
  milestones.

## Licence

De Twaalf Werken Licentie, in `LICENSE.md`. Playing is free; copying and
changing the game has conditions. The work of others in here keeps its own
licence.
