# Art direction: de Kijkdoos

**The game is a peep-show box (a *kijkdoos*): a hand-painted wooden toy town of
old Holland, lit and filmed like a miniature television set, in the colours of
Anton Pieck. The crew are jointed wooden dolls dressed as a student
fraternity. The spirits are the one thing in the box that is not made of wood
and paint: they are light, mist and cold.**

Read this before you make or change anything a player can see: a model, a
shader, a light, an effect, a screen, a picture. The rules are short on
purpose. `tools/keur_stijl.py` checks the ones a program can check, and
`tools/toon_sfeer.sh` photographs the levels so you can check the rest by eye.
The pictures in `docs/stijl/` show the target; `mood/` holds the references
they were drawn from.

## The seven rules

1. **Geen blokjes te tellen.** Nothing shows pixels, texels, dither or a
   grid. If you can count squares, it is wrong. Colour lies on a surface as a
   soft wash: a base tone with slow gradients in it, and detail painted in as
   soft shapes that stay close to the base. No texture is sampled with
   `filter_nearest`.
2. **Vorm is hoekig, kleur is zacht.** Shapes are low-poly, with flat facets
   and clear silhouettes. Colour and light move over them in gradients. A
   model is read by its outline and its three or four big colour fields, not
   by its texture.
3. **Hout, licht en nevel.** There are three materials. *Painted wood* is
   everything of the living: houses, trees, dolls, tools. It is matte; nothing
   is glossy except water, glass and the ball. *Light* is amber or zeevonk and
   nothing else (rule 4). *Mist* gives depth and hides what should be feared.
4. **Barnsteen is van ons, zeevonk is van hen.** Friendly light is one warm
   amber: lamps, windows, coins, the guild. Spirit light is one cold cyan.
   Nothing else glows. Red is for danger and damage, never for light.
5. **Het licht vertelt.** The brightest thing on screen is a light or
   something lit by one. The world sits in the lower middle of the value
   range and is a little unsaturated, so that lamps, class colours, cheese and
   zeevonk carry the picture. Every level has one *uur* (hour), and the hour
   sets sky, sun, fog and grade together.
6. **Griezelen door weglaten.** Horror is what the box loses: warmth, colour,
   lamps, sight. It is never blood or gore, and the crew never notice. How
   far it goes is the *griezelpeil* of a chapter, below.
7. **Papier voor de mens.** What is told to the player is ink on old paper:
   parchment, iron-gall ink, a wax seal. The world never shows a flat panel or
   a default font.

## Palette

Eight families from `docs/rough-ideas.md`, with the tones to use. Take a tone
from this table before you invent one. The same values are in
`sfeer/palet.gd` for code.

| Family | Tone | Hex | Used for |
| --- | --- | --- | --- |
| Veenbruin | veen | `#5a4a36` | Mud, peat, bog |
| | eik | `#6b4a2f` | Timber, furniture, doll wood |
| | teer | `#2e2622` | Tarred wood, iron, deepest shade |
| Baksteenrood | baksteen | `#a2523c` | Walls, chimneys |
| | dakpan | `#b8603f` | Roof tiles, autumn leaf |
| Dakzwart | lei | `#414a5a` | Slate roofs, cobble shade, cast iron |
| | kei | `#8d8a80` | Cobbles, stone |
| Kalkwit | pleister | `#e6dcc3` | Plaster, sails, bone |
| | perkament | `#f4ecd6` | Paper, the lightest tone of the interface |
| Poldergroen | wei | `#6a9a3c` | Grass in sun |
| | mos | `#3f6e33` | Grass in shade, hedges, moss |
| | hooi | `#c9a24e` | Reed, thatch, hay, dry grass |
| Waterblauw | sloot | `#2c5f86` | Water |
| | nachtblauw | `#1b2440` | Night sky, deep shadow |
| | schemerpaars | `#5d4a78` | Dusk sky, shadow at dusk |
| | ochtendgrijs | `#b8c4d0` | Morning mist |
| Barnsteen | barnsteen | `#ffb84a` | Every friendly light. Paint a texel this exact colour and it glows |
| | vlam | `#ffe2a0` | The core of a flame, a highlight on brass |
| | kaasgeel | `#f2c230` | Cheese, coins |
| Zeevonk | zeevonk | `#4fd6c8` | Spirit eyes, cores, bars |
| | diep zeevonk | `#2a9a94` | The inner light of a spirit, bog glow |

Three more for people and paper:

| Tone | Hex | Used for |
| --- | --- | --- |
| inkt | `#2b2118` | Text, lines |
| sepia | `#5a3d28` | Second ink, frames |
| lakrood | `#9e2620` | Wax seals, banners, danger, damage |
| mepper | `#b5482f` | The Mepper's coat |
| bouwkundige | `#2f6fb5` | The Bouwkundige's coat |
| hardrijder | `#2c8978` | The Hardrijder's coat |

A surface uses one tone and at most two neighbours of it (a shade and a
light, within about 15% in value). Saturated colour is small: a coat, a
flag, a cheese, a lamp.

## Hours and the griezelpeil

A level takes its whole look from one *uur*, a scene in `sfeer/` that it
instances as one node, `Licht`. Never put a `WorldEnvironment` or a sun in a
level, or in anything else a player sees: the menu's backdrop has an hour
too. An hour is one node (`sfeer/uur.gd`) with its sky, sun, mist, grade,
lens and drifting motes in the inspector; what all hours share is in
`sfeer/uur_basis.tscn`. To give one level a lower sun or thicker mist, change
those values on its `Licht` node. A new hour is a copy of an hour scene with
other values, and a row in the table below.

| Uur | Scene | Sky | Sun | Mist | Where |
| --- | --- | --- | --- | --- | --- |
| Eerste licht | `sfeer/ochtend.tscn` | Pale gold at the horizon into washed blue | Low, pale gold, long shadows | Thick, light, glowing in the sun | The Gildehof, the cheese market |
| Schemer | `sfeer/schemer.tscn` | Amber at the horizon through violet into night blue, first stars | Almost down, orange | Thin, violet | The Warande |
| Nacht | `sfeer/nacht.tscn` | Night blue, stars, a moon | None; a faint cold moon | Low and dense; lamps make islands | Later chapters |

The *griezelpeil* runs with the story and with the water:

| Peil | What changes | Example |
| --- | --- | --- |
| 0 Feest | Full colour, many lamps, pennants | The Gildehof |
| 1 Onraad | Mist comes in; spirits are funny thieves | The cheese market, the Warande |
| 2 Schemer | Fewer lamps, longer shadows, colour starts to drain away from the lamps | The first campaign ends here |
| 3 Nacht | Only lamp islands have colour; zeevonk shows in the mist before the spirits do | Later |
| 4 De Wolf | Lamps go out when spirits pass; the mist closes to a few metres | Bosses, the last towns |

The first campaign stays at 2 or below. Raising the peil is a change to the
hour and to how many lamps a level has, never to the models.

## Models

- Models are made in Crocotile (`CLAUDE.md` has the steps). The atlas is 16
  pixels per metre and stays small.
- The game does not show the atlas as painted. On import
  (`sfeer/model_materiaal.gd`) every tile becomes paint, and the material
  (`sfeer/model.gdshader`) shows a face as a wash: the mean tone of its tile,
  with the tile's detail lying softened in it. So paint for the wash: two to
  four tones per tile, shapes of two pixels or more, no dither, no
  single-pixel noise. A line one pixel wide becomes a soft seam, which is
  right for planks, mortar and panes. The edge of a cut-out (leaves, a gap in
  a fence) is rounded, so a part one pixel wide can break up: make it two.
- The look of all models is set in one place, the defaults of
  `sfeer/model.gdshader`. Do not give a model its own material to make it
  fit; change the atlas, or the defaults for all.
- A `Model` and a `Strooisel` have `variation`: how far the tone of one
  placed model lies from the next, so that a row of the same house is not one
  colour.
- A texel of exactly `#ffb84a` glows amber. Use it for panes and lamp glass.
- Paint body parts that the game tints (the doll) almost white.
- Silhouette first: at 30 m a model must read by outline alone.
- Look at a model with `tools/toon_model.sh NAME`. After changing
  `sfeer/model_materiaal.gd` run `tools/herimporteer_modellen.sh`; after
  changing how models look, `tools/maak_plaatjes.sh` renders the pictures of
  the interface again.
- A prop that gives light is a small scene in `sfeer/` with the model and its
  lights. A friendly light is `barnsteen`, has no shadow unless it is the only
  light near, and reaches 6 to 12 m.

## Ground, water, mist

- Ground (`bouwdoos/veld.gdshader`) and cobbles (`bouwdoos/keien.gdshader`)
  are painted in the shader, in soft patches and rounded stones, with no texel
  grid and no texture. Wet stone and mud take a sheen so that lamps lie on
  them. The tones are properties of `Veld`, `Straat` and `Plein`.
- Water is a dark, calm sheet of flat facets that mirrors lamps and sky.
- Mist is the bog's own sheet (`bouwdoos/veennevel.gdshader`) plus the hour's
  fog. Mist is lit by what stands in it: amber near lamps, zeevonk near
  spirits.

## The lens

Every hour ends in the same lens (`sfeer/lens.tscn`), which makes the picture
read as a miniature on film: a slight blur far away and at the screen's edge,
a soft vignette, fine grain, a warm halation around lights, and the hour's
grade. It is subtle; turning it off (`lens` on the hour) should look bare,
not different. The interface is drawn over the lens, never behind it.

## Effects

- An effect is light or dust: additive glints, soft streaks, puffs. No sprite
  with hard edges, no pixel particles.
- Friendly effects are amber and warm white; spirit effects are zeevonk; an
  impact kicks up dust in the tone of what was hit.
- An effect lasts under a second unless it is the point of the moment.

## The crew and the spirits

- A kolver is a jointed wooden doll: turned limbs, a painted face, visible
  joints. Proportions are a toy's: big head, big hands, short legs.
- The dress is a student fraternity's on parade: blazer in the class colour,
  striped tie, slicked hair or a parting, epaulettes and a medal that nobody
  awarded. They are loud, pleased with themselves and never afraid; the joke
  is that the world around them is getting darker and they have not noticed.
- Players are told apart by a silly hat, classes by coat colour and outline.
- A spirit is pale, cold and half there: grey-blue body, zeevonk eyes and
  core, edges that fade into mist. It has no wood grain, no joints, no amber.
  Early spirits are comic thieves; the fear comes later, from scale and from
  what they do to the light.

## The interface

- Parchment panels, ink text, lakrood for the one thing that matters.
- `IM Fell English` for text, its small caps for labels, `UnifrakturMaguntia`
  for one title per screen and nothing else.
- All fonts and panel pictures come from the one theme,
  `sfeer/papier/thema.tres`; a scene does not set its own. The fonts are in
  `sfeer/papier/letters/` and nowhere else.
- Text in the world (a signboard, a label on a range) is the same ink and
  the same fonts, on something that could carry it: a board, a banner. A
  script that makes a `Label3D` dresses it with `sfeer/papier/opschrift.gd`.

## Generated pictures

`tools/verzin_plaatje.sh` makes a picture from a prompt on this machine. Use
it for flat things: an illustration on paper, a sky or grain texture
(`--circular` makes it tile), a style frame for this document. Do not use it
for a model's atlas or in place of a model.

Start a prompt for the world with the house style, then say what is in the
picture:

> hand-painted wooden toy diorama filmed as a miniature television set from
> the 1980s, low-poly faceted shapes, matte painted wood with soft smooth
> colour gradients and no texture detail, muted Anton Pieck palette of ochre,
> brick red, moss green and slate blue, cinematic lighting, tilt-shift shallow
> depth of field, subtle film grain

For an illustration on paper (the story board, the book) use instead:

> pen and watercolour illustration in the manner of Anton Pieck, fine brown
> ink lines, muted washes of ochre, brick red, moss green and slate blue on
> aged cream paper, crooked late-medieval Dutch street, cosy and a little eerie

Look at every picture before it goes in; a generated picture that breaks a
rule above is thrown away, not repaired.

## Before you say it is done

1. `tools/keur_stijl.py` prints no failure.
2. `tools/toon_sfeer.sh` has photographed the levels, and you have opened the
   sheet and compared it with `docs/stijl/`. For an hour no level uses yet:
   `UUR=nacht tools/toon_sfeer.sh /tmp/nacht`.
3. What you added can be changed in the editor: a colour, a strength, a place
   is an exported property or a shader parameter, not a number in code.
4. A new colour comes from the palette. If the palette lacks it, add the tone
   to the table above and to `sfeer/palet.gd` in the same change.
