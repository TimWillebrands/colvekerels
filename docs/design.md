# Art direction: het Zwarte Veen

**The game is a grim, late-medieval Low Countries sinking into a black bog,
built in low-poly and painted in texels like a dark-fantasy shooter of the late
nineties (Graven is the model), but lit like a game of today: fire, moon, mist
and moving shadow. Bosch and Bruegel painted this country; Anton Pieck only
drew its crooked houses. The crew are jointed wooden dolls dressed as a student
fraternity, loud and unafraid. The spirits are what the bog gives back.**

Read this before you make or change anything a player can see: a model, a
shader, a light, an effect, a screen, a picture. The rules are short on
purpose. `tools/keur_stijl.slarp` checks the ones a program can check, and
`tools/toon_sfeer.slarp` photographs the levels so you can check the rest by eye.
The pictures in `docs/stijl/` are photographs of the game as it should look:
the korpshuis (`korpshuis`, `zaal`), the levels of the campaign (`duinen`,
`stroe`, `wiron`), the crew (`kerels`), the spirits (`geesten`, `schipper`) and
a talk with a guide (`gesprek`). `mood/`
holds references.

## The seven rules

1. **Verf in korrels, geen blokken.** A surface is hand-painted and you may
   see its texels: 64 to the metre, unfiltered, each a little different from
   the next. What you may never see is a block: a 16-pixel grid, a flat tile
   of one colour, a blurred wash. The game makes the paint from the atlas when it
   reads a model (`slarp/toneel/verf.slarp`); ground and stone paint theirs in the
   shader.
2. **Rond is rond, scheef is scheef.** Shapes are low-poly, never voxels. A
   wheel is a ring of twelve sides, a trunk tapers, a roof sags, a post leans.
   Nothing is a stair of little cubes unless it is a stair, and nothing that
   people or weather made stands perfectly square. `tools/keur_stijl.slarp`
   counts the pixel-wide stair faces of every model and fails above a few.
3. **Hout, steen, ijzer, en wat rot.** Weathered timber, brick and stone,
   forged iron, thatch and slate; and on all of it damp, moss and soot.
   Nothing is new, clean or glossy; rain makes what faces the sky shine.
4. **Vuur is van ons, zeevonk is van hen.** Friendly light is fire: one warm
   amber, and it moves (it flickers, it throws shadows, it lights the mist).
   Spirit light is one cold cyan, zeevonk. The moon is the only other light.
   Nothing else glows. Red is for danger and damage, never for a lamp.
5. **Het donker vertelt.** The world lies low in the value range and black is
   allowed. Light makes islands in it, and mist hides what should be feared.
   Every level has one *uur* (hour), which sets sky, sun or moon, mist and
   grade together; every light that matters throws a shadow. One place is
   allowed to be cheerful: a campaign may open in daylight, so that players
   learn the game in the open and the dark has something to take away.
6. **Griezelen mag gezien worden.** The macabre is welcome: bone, rot, hollow
   eyes, a gallows, the drowned. Gore is not: no blood, no wounds, and the
   crew never notice any of it. How far it goes is the *griezelpeil* of a
   chapter, below.
7. **Papier voor de mens.** What is told to the player is ink on old paper:
   parchment, iron-gall ink, a wax seal. The world never shows a flat panel or
   a default font.

## Palette

The tones to use. Take a tone from this table before you invent one. For the
screens they have names in `slarp/teken/papier.slarp`. These are the colours of the
paint in an atlas; the material of the models lays them a little darker and greyer
in the world (`slarp/teken/stof.slarp`), so do not darken them yourself.

| Family | Tone | Hex | Used for |
| --- | --- | --- | --- |
| Veenbruin | veen | `#5a4a36` | Mud, peat, bog |
| | eik | `#6b4a2f` | Timber, furniture, doll wood |
| | teer | `#2e2622` | Tarred wood, deepest shade of wood |
| | roet | `#17130f` | Soot, a doorway, the inside of a hood |
| Baksteenrood | baksteen | `#a2523c` | Walls, chimneys |
| | dakpan | `#b8603f` | Roof tiles, autumn leaf |
| | roest | `#7a3b22` | Rust on iron, dead leaf, old blood-red of a banner |
| Dakzwart | lei | `#414a5a` | Slate roofs, cobble shade, cast iron |
| | kei | `#8d8a80` | Cobbles, stone |
| Kalkwit | pleister | `#e6dcc3` | Plaster, sails |
| | perkament | `#f4ecd6` | Paper, the lightest tone of the interface |
| | been | `#cfc6a8` | Bone, a skull, a tooth |
| Poldergroen | wei | `#6a9a3c` | Grass in sun |
| | mos | `#3f6e33` | Grass in shade, hedges, moss |
| | hooi | `#c9a24e` | Reed, thatch, hay, dry grass |
| | gal | `#7d8f2e` | Rot: bog water, slime, a sick leaf |
| Waterblauw | sloot | `#2c5f86` | Water |
| | nachtblauw | `#1b2440` | Night sky, deep shadow |
| | schemerpaars | `#5d4a78` | Dusk sky, shadow at dusk |
| | ochtendgrijs | `#b8c4d0` | Morning mist |
| | maan | `#9db4d8` | Moonlight, frost, the cold side of things |
| Barnsteen | barnsteen | `#ffb84a` | Every friendly light. Paint a texel this exact colour and it glows |
| | vlam | `#ffe2a0` | The core of a flame, a highlight on brass |
| | kaasgeel | `#f2c230` | Coins, a cheese, anything brass and new |
| Zeevonk | zeevonk | `#4fd6c8` | Spirit eyes, cores, bars |
| | diep zeevonk | `#2a9a94` | The inner light of a spirit, bog glow |

Three more for people and paper:

| Tone | Hex | Used for |
| --- | --- | --- |
| inkt | `#2b2118` | Text, lines |
| sepia | `#5a3d28` | Second ink, frames |
| lakrood | `#9e2620` | Wax seals, banners, danger, damage |
| pop | `#cfc6a8` | The coat of undyed linen of who has no class yet: the same as been |
| mepper | `#b5482f` | The Mepper's coat |
| bouwkundige | `#2f6fb5` | The Bouwkundige's coat |
| hardrijder | `#2c8978` | The Hardrijder's coat |
| bezweerder | `#6b4a8c` | The Bezweerder's coat |
| foerier | `#c08a2e` | The Foerier's coat |
| ratelaar | `#7f9a34` | The Ratelaar's coat |

A surface uses one tone and at most two neighbours of it (a shade and a
light, within about 15% in value). Saturated colour is small: a coat, a
flag, a cheese, a lamp.

## Hours and the griezelpeil

A level takes its whole look from one *uur*: one thing in its document, `Licht`,
of a kind of `group uur`. Nothing else in a level, or in anything else a player
sees, brings a sky or a sun: the menu's backdrop has an hour too. The keys of an
hour are its sky, sun, mist, grade, lens and drifting motes, and the editor shows
them all. To give one level a lower sun or thicker mist, change those keys on its
`Licht`. A new hour is a new kind in `wereld/soorten.slarp`, with other defaults,
and a row in the table below.

| Uur | Kind | Sky | Sun | Mist | Where |
| --- | --- | --- | --- | --- | --- |
| Zeeochtend | `zeeochtend` | Clear blue, thin sea cloud, whose shade drifts over the land | Low and golden, long blue shadows, colours at their fullest | None; blue air in the distance, and sand that blows | De duinen van Kinhem |
| Veennacht | `veennacht` | Night, low cloud | None; a veiled moon | Ground fog that fills the ditches and laps over the dike, clear above head height | Stroe |
| Stormnacht | `stormnacht` | Black, with torn cloud driven past a full moon | None; the moon over the sea, bright and hard. The shade of the clouds drives over the town, so a street is lit in patches and fire stands out | Thin, so that ships show on the horizon; low in the streets, where lamps and spirits light it; spray blows by | Wiron, the start menu |
| Klare nacht | `nacht` | Night blue, torn cloud, a cold moon | None; the moon, blue and hard | Dense and blue; lamps make islands | The korpshuis |
| Grauw | `ochtend` | A lid of grey cloud, a pale tear at the horizon | Low, cold, weak; long soft shadows | Thick and grey; the far side of a square is a shape | The test range (`proefbaan`) |
| Veenschemer | `schemer` | Bog green going black, a dull ember where the sun sinks | Almost down, a dull red disc that lights little | Low and green; fire turns it sallow | No level yet |

The *griezelpeil* runs with the story and with the water:

| Peil | What changes | Example |
| --- | --- | --- |
| -1 Mooi weer | Daylight; the spirits sleep on the road and what is wrong lies in the details: a coat, a name on a wreck | The first level of a campaign |
| 0 Onraad | Night, but at home: many lamps, songs, spirits only as practice dummies | The korpshuis |
| 1 Schemer | Mist comes in, the lamps are islands, something walks on the dike | Stroe |
| 2 Nacht | Only fire has colour; zeevonk shows in the mist before the spirits do | Wiron |
| 3 De Wolf | Lamps go out when spirits pass; the mist closes to a few metres | The Schipper, bosses |

Raising the peil is a change to the hour and to how many lamps a level has,
never to the models.

## Light

Low-poly is made by its light, so light is where the frame time goes.

- A lamp that matters throws a shadow: every lantern, every fire, the moon.
  A window glows and spills (no shadow), and up close there is a room behind
  its leaded panes, each with its own candle. Small accents only glow. Give a
  light its shadow without counting: every fire can have one.
- Fire moves. A friendly light is a `vuurlicht`: amber, it flickers, reaches 6 to
  12 m and lights the mist around it. Put one in a level, or give it to a model in
  `wereld/modellichten.slarp`; then it comes along wherever that model stands. Does
  the model hold the flame, as a lantern does, then the light says `housed`, or the
  lamp stands in the shade of its own cage.
- Every kolver carries a light, and every tower that shoots has a small fire
  without a shadow (there can be dozens): the crew and what they built are
  the islands of light in a level.
- What happens gives light: a struck ball, a burst, a tower's shot, a spirit.
  A spirit carries its own zeevonk into the dark and onto the walls it passes.
- By day there is no fire to make islands, so the sun and the clouds do it; see
  *Daylight* below.
- The lantern does the rest: light that comes round corners, shade where two things
  meet, lamps mirrored in wet ground, mist that takes the colour of the lamps in it,
  a glow on what is bright. The mist lies low: thick to head height, thin above, so
  roofs and the sky stay clear and what is far fades into the haze on the horizon.
  Do not bake light into an atlas; paint the surface, not its shadow.

### Daylight

At night the dark does the composing. By day everything is lit, and a scene has to
hold together without mist or lamps. More effects do not help; these do:

- **Temperature instead of brightness.** The sun is pale and warm, and its shade is
  lit by the sky and is blue. Shade is never the same paint, only darker: raise
  `ambient` and give `ambient_colour` a real blue until shade on bare sand reads as
  cool. What the sand throws back (`bounce`) warms the foot of things.
- **Spots of sun.** The shade of clouds drifts over the land (`cloud_shade`,
  `cloud_size` on the hour), so there is always one dune in the light and one out of
  it. Trees, eaves and cliffs do the same nearby: put them where the eye should go.
- **Never noon.** The sun stands at 25 to 40 degrees, so that a lit side and a shaded
  side meet in a clear edge and shadows draw on the ground.
- **Calm faces, small deep darks.** Sand and grass stay quiet; the shadow lies on them.
  The black is under a bush, in a tent, between crates, and makes the sun brighter.
- **Leaves against the light.** Towards the sun, grass and crowns glow where it shines
  through them, brightest along the rim, and the trunks stay dark. A path that leads
  into the sun shows this best.
- **Air, not fog.** What is far off turns towards the blue of the shade (`haze_colour`),
  and still shows its shapes.
- **One wind.** The grass, the trees, the clouds and the sand all move with the wind of
  the hour (`wind`, `gusts`), and nothing moves for its own sake. Sand blows over the
  ground in ribbons and smokes off the crests, and lies in the same sun and the same
  shade as what it blows over.

### What it may cost

One renderer draws everything, *de toverlantaarn* ([The lantern](maken.md#the-lantern)):
every fire throws a shadow, light really comes round corners, wet ground mirrors what
is out of view, and the mist on the bog is a volume that stands between things.

The start menu and the menu of a match have a sheet *Beeld* with three settings, *Laag*, *Midden* and *Hoog*
(`wereld/waarden/beeldstanden.slarp`). They only say in how many lines the world is
drawn, before it is made as large as the window; the light is the same in all three.
A graphics card that cannot keep up gets fewer rays by itself, which hardly shows, and
then fewer lines.
*Hoog* is the picture this document describes, and the picture tools use it.
`--beeld=laag` picks one for a single run.

On the same sheet a player can pick a [lighter way](maken.md#lighter-ways) for the
shadows, the light that bounces, the reflections and the mist, each by itself. What
this document describes is the way it is without them, but they must hold to it too:
judge them with `LICHTER=alles tools/toon_sfeer.slarp /tmp/licht`. A graphics card without
hardware for ray tracing begins with all four, as it has no time for the finest ways.

## Models

- Models are made in Crocotile (`CLAUDE.md` has the steps). The atlas is 16
  pixels per metre and stays small. `tools/croc.slarp` writes Crocbrain's
  operations from a short script and keeps the rules below for you.
- **Shape first, and no voxels** (rule 2). Round things are turned
  (`lathe`): 8 sides for a post or a hub, 10 to 12 for a wheel or a
  barrel. Sloped and crooked things are a `board` with a turn, or a `quad`
  between four points. Lean posts 2 to 6 degrees, let roofs sag, taper what
  grows. Do not build a curve or a slope as a stair of small boxes, and do
  not use `sprite_relief`: it cuts a picture into pixel stairs. Leaves, reed
  and grass are crossed or fanned faces with a painted cut-out, never a
  cut-out pushed into thickness.
- A model is read by its outline: at 30 m it must read by outline alone, and
  that outline should not be a box.
- **Texels are square and one size**: a face of W by H metres takes W x 16 by
  H x 16 pixels of a tile (`brush` and `board` in `tools/croc.slarp` do this). A
  whole tile squeezed onto a thin face shows as stretched paint. The game keeps
  to this too: a deck made to measure in a match is sawn, not pulled
  (`slarp/bouwsels/maatwerk.slarp`).
- **Paint flat and clear; the game weathers it.** When it reads a model
  (`slarp/toneel/verf.slarp`) every tile becomes fine paint, 64 texels to
  the metre: stair-stepped pixel edges become slants, edges wander, and grain,
  streaks and blotches are painted in along the lines of the tile. From the
  same paint it makes a relief, so a dark line one pixel wide becomes a
  groove that lamps rake over. So in the atlas: a base tone, a shade and a
  light of it, and lines for planks, courses, panes and seams. No dither, no
  noise, no highlights or shadows painted in.
- The look of all models is set in one place, `slarp/teken/stof.slarp`. Do not give a model its own material to make it
  fit; change the atlas, or the defaults for all.
- A `model` and a `strooisel` have `variation`: how far the tone of one
  placed model lies from the next, so that a row of the same house is not one
  colour.
- A texel of exactly `#ffb84a` glows amber and wavers. Use it for panes and
  lamp glass.
- Paint body parts that the game tints (the doll) almost white.
- Look at a model with `tools/toon_model.slarp NAME` (at night, by one fire, as
  the game lights it) and `LICHT=werk tools/toon_model.slarp NAME` (a grey
  workshop light, to judge the shape). After changing how models look,
  `tools/maak_plaatjes.slarp` renders the pictures of the interface again.

## Ground, water, mist

- Ground and cobbles are painted in the shader (`slarp/toverlantaarn/shaders/`), in
  the same texels as the models: 64 to the metre, laid in the plane of the ground.
  Stone and mud are wet and take a sheen so that lamps lie on them. The tones are
  keys of the `veld`, the `straat` and the `plein` of a level.
- Grass near the player is short turf with depth, in blades of one texel;
  tufts take the light of the meadow they stand in, so they are never black
  spikes on it.
- Water is a dark sheet of flat facets that mirrors lamps and sky.
- The open sea is always the prefab `open_zee`: triangles, with long waves that lift
  them. By day it is bright and has foam on its crests; in a church or a bog it lies
  still and nearly black; in a storm at night zeevonk burns in whole triangles, high
  on the waves.
- Mist is the bog's own sheet, on every `veld` that is `boggy`, plus the hour's fog. Mist is lit by what stands in it: amber near lamps, zeevonk near
  spirits. It lies on the land and pools where the land is low. It may be
  thick at the feet, but a spirit at 50 m must still show by its glow. The
  bog's sheet is thin and dark, a hint of where the bog is, and its own faint
  light is zeevonk: the bog is theirs.

## The lens

Every hour ends in the same lens: the picture is sharp
from edge to edge and near to far (texels are the look; do not blur them),
with a heavy vignette, fine grain, a glow around lights, and the hour's
grade. Turning it off (`lens` on the hour) should look bare, not different.
The interface is drawn over the lens, never behind it.

## Effects

- An effect is light, sparks or smoke: additive glints, streaks, embers,
  puffs. It lights what is near it when it is the point of the moment.
- Friendly effects are amber and warm white; spirit effects are zeevonk; an
  impact kicks up dust in the tone of what was hit.
- An effect lasts under a second unless it is the point of the moment.

## The crew and the spirits

- A kolver is a jointed wooden doll: turned limbs (round, not boxes), a
  painted face, visible ball joints. Proportions are a toy's: big head, big
  hands, short legs. The wood is old and the paint is chipped.
- The dress is a student fraternity's on parade: blazer in the class colour,
  striped tie, slicked hair or a parting, epaulettes and a medal that nobody
  awarded. They are loud, pleased with themselves and never afraid; the joke
  is that the world around them is dark and they have not noticed.
- Nobody is bare: a class begins in a plain outfit in faded colours, and every
  node of the growth web makes its doll louder (see
  [What the web makes of a kolver](spelontwerp.md#what-the-web-makes-of-a-kolver)).
- Players are told apart by a silly hat, classes by outline and, at the start, by
  coat colour. Who strays over the web gets a coat between two of those colours:
  always a clear one, never grey or brown.
- A spirit is what the bog gives back: drowned, gaunt, wrapped in rotten
  cloth and peat, with bone showing. Grey-blue and peat-brown body, zeevonk
  eyes and core, edges that fray into mist. It has no fresh wood, no clean
  colour, no amber. Even the smallest is unsettling before it is funny; the
  big ones are frightening by scale and by what they do to the light.

## The interface

- Parchment panels, ink text, lakrood for the one thing that matters. The
  paper is old and sallow (`sheet` in `sfeer/papier/beelden/maak_beelden.slarp`):
  a pale sheet would outshine every lamp in a dark town.
- `IM Fell English` for text, its small caps for labels, `UnifrakturMaguntia`
  for one title per screen and nothing else.
- All fonts and panel pictures come from one place, `slarp/teken/papier.slarp`; a
  screen does not bring its own. The fonts are in `sfeer/papier/letters/` and
  nowhere else.
- Text in the world (a signboard, a label on a range) is the same ink and
  the same fonts, on something that could carry it: a board, a banner. A
  sign in a level is a `bordje`, and what the game hangs up itself goes through
  `slarp/toneel/opschrift.slarp`.

## A talk is a painting

While somebody talks with a guide the picture is a miniature from an old Dutch book: the
bands and the gold of a tenth-century manuscript, in the ink and the watercolour of Anton
Pieck. It is the one place where the rules above about dark and grain do not count.

- **Parchment is the lightest thing.** All paint is a glaze on it, and a dark room makes a
  light picture. At the edges the paper stays bare.
- **Flat bands behind the people**: hooi, lakrood, sloot and mos, a little dulled. They hide
  whatever is far, so nothing draws the eye but who speaks.
- **Ink goes round the people first.** Their line is dark and whole; all the rest has a
  thinner one in sepia. Hatching makes the dark, not black.
- **Gold is for who speaks**: a disc behind the head, that goes to the other when the other speaks.
- **It is a made thing.** The lines tremble and are drawn anew a few times a second, and it
  hangs in a carved frame.
- **The view stands still** in a talk, and the people hardly move. A frame holds both of
  them from the head to below the knee, at the height of their chest, with something flat behind.

**A face is a flat picture on the wood**, of ink and some white, that changes in steps: no
part of a head ever moves for a mood. That it is stiff is the charm of it. A mood must
be told from the mouth and the brows alone, at the size of a thumb.

Guides are dolls as the crew are, in the clothes of the eleventh century: a gown, a hood, an apron, and
one thing that says what they do. Wool, linen and leather in the tones of the palette, and
never the coat of a class or a silly hat.

## Generated pictures

`tools/verzin_plaatje.slarp` makes a picture from a prompt on this machine. Use
it for flat things: an illustration on paper, a sky or grain texture
(`--circular` makes it tile), a style frame for this document. Do not use it
for a model's atlas or in place of a model.

Start a prompt for the world with the house style, then say what is in the
picture:

> dark fantasy first-person game screenshot in the style of a late-1990s
> shooter with modern lighting, low-poly late-medieval Dutch town at night,
> chunky hand-painted pixel textures, crooked timber and brick houses, thick
> blue mist, warm firelight from lanterns with long shadows, wet cobbles,
> muted palette of peat brown, brick red, slate blue and moss green

For an illustration on paper (the story board, the book) use instead:

> pen and watercolour illustration in the manner of Anton Pieck, fine brown
> ink lines, muted washes of ochre, brick red, moss green and slate blue on
> aged cream paper, crooked late-medieval Dutch street, cosy and a little eerie

Look at every picture before it goes in; a generated picture that breaks a
rule above is thrown away, not repaired.

## Before you say it is done

1. `tools/keur_stijl.slarp` prints no failure.
2. `tools/toon_sfeer.slarp` has photographed the levels, and you have opened the
   sheet and compared it with `docs/stijl/`. For an hour no level uses yet:
   `UUR=nacht tools/toon_sfeer.slarp /tmp/nacht`.
3. What you added can be changed in the editor: a colour, a strength, a place
   is a key in a document, with its help in `wereld/soorten.slarp`, not a number
   in code.
4. A new colour comes from the palette. If the palette lacks it, add the tone
   to the table above in the same change.
