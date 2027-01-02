# Colvekerels

Game, blend of gold-with-friends, bloons td6, with specs of mindustry and movement-/class-shooters (tf2)

Inspiration and ideas can be found in ./docs/rough-ideas.md

Systems and assets should be usable/changable from the editor so make parameters and placement available in the editor.

## The rules: docs/kern.md

The whole game is Slarp. Its rules belong in the core, the folders of `slarp/`
that have a door (`deur.slarp`); its numbers belong in the documents of
`wereld/`; `slarp/partij/` is the shell around them in a match. Read
`docs/kern.md` before you write or change a rule, and change `docs/regels.md`
with it. `docs/maken.md` tells how to build, run and test, and where to change what.

## New levels go in the player's own folder

A level or campaign that the user asks for goes in `~/.local/share/Colvekerels/wereld/veldtochten/NAME/`, not in `wereld/`: the installed game
has it at its map table and under **Kies een veld** at once, without a build. The tools of `tools/werkplaats_mcp.slarp --eigen` write there, and try it in a game that nobody sees. `docs/maken.md`, "A level of your own", has the shape and how to check it. Put it in `wereld/` only when
the user says that it comes with the game, or when it needs a new model, sound or kind.

## Prove it in the running game: it takes seconds

The skill `verify-torengolf` plays the real game by a script, without drawing what nobody looks at: a scenario takes 2 to 6 seconds, and
all 65 together half a minute (`.claude/skills/verify-torengolf/alles.slarp`). So play them often: those of what you change
(`alles.slarp boek bouwwiel`) while you work, and all of them before you say that it is done. Run them in the foreground and wait: no
background job, no `sleep`, no loop that looks in a log. Leave out `VERIFY_REALTIME=1`, which plays by the clock.

## The look: docs/design.md

`docs/design.md` is the art direction ("het Zwarte Veen"): a grim marsh town
of old Holland, low-poly and painted in coarse texels like a dark-fantasy
shooter of the late nineties (Graven is the model), lit like a game of today.
Read it before you make or change anything a player can see: a model, a
shader, a light, an effect, a screen, a picture. Its short form:

- Paint shows grains (64 texels a metre, unfiltered), never blocks: no
  16-pixel grid, no flat tile, no blur. The game makes the paint from the atlas.
- Shapes are low-poly, never voxels: round things are turned (`lathe`), posts
  lean, roofs sag. No stair of little cubes, no figure made of plain boxes.
- A level takes sky, sun or moon, mist, grade and lens from one hour: one thing
  `Licht` of a kind of `group uur` in `wereld/soorten.slarp`. Nothing else brings
  a sky or a sun.
- Light is fire (amber, ours), zeevonk (cyan, the spirits') or the moon, and
  nothing else. Fire moves and throws shadows: a fire light is
  a `vuurlicht`, in a level or in `wereld/modellichten.slarp`.
- The world is dark and black is allowed; light makes islands in it.
- Colours come from the palette in `docs/design.md`.
- Text is ink on old paper: the looks of `slarp/teken/papier.slarp` and the fonts
  in `sfeer/papier/letters/`.
- The macabre is welcome (bone, rot, hollow eyes), gore is not. The first
  campaign stays tame.

Before you say a visual change is done: `tools/keur_stijl.slarp` prints no
failure, and you have opened the sheet of `tools/toon_sfeer.slarp` and compared
it with `docs/stijl/`. After changing how models look (`slarp/toneel/verf.slarp`,
`slarp/teken/stof.slarp`, or a model that has a picture) run
`tools/maak_plaatjes.slarp`.

## 3D models: Crocotile first

Crocotile is the default for 3D models: the `crocotile` MCP server (Crocbrain)
with the `crocotile-3d` skill. Another tool is fine when it suits the job
better. Choose it yourself, and say in a line what you used and why:

- **Sculta** (the `sculta` MCP server and skill): for shapes that are awkward
  in tiles, such as cuts, lofts, bent tubes and gears, and for quick studies of
  a shape. Z is up in its scripts; check which way the `.glb` stands.
- **Shapes from code** (`slarp/toneel/`): for shapes that must follow the game or a
  key in the editor. A `blok` in a document is fine for blocking out and tests.

`docs/design.md` holds whatever the tool. A Sculta model does not fit the
pipeline by itself yet: without a 16-pixel atlas the game gives it flat
colour instead of paint, and `tools/keur_stijl.slarp` fails a model in `modellen/`
that has no `.crocotile` source. So use Sculta freely for studies, and to work
out a shape that you then build in Crocotile. If a Sculta model should go into
the game itself, tell the user what that needs first.

The steps for a Crocotile model:

1. Model in `art/`, the server's workspace. Name files `name-01.crocotile`,
   `name-02.crocotile` and so on. Save a new revision for each round of
   changes worth keeping. Use lowercase Dutch names with `_` between words.
2. One unit is one metre, Y is up, the front faces +Z and the origin is the
   middle of the footprint, on the ground. Keep `tile_size` 16 and
   `base_unit` 16: the game counts on them. Follow the art direction in `docs/design.md`.
3. Look at it with `scene_preview` from the front and at three quarters, then
   run `scene_check`. `tools/croc.slarp` scripts a build (boards, turned parts,
   brushes with square texels) and makes a sheet of four views. Do not use
   `sprite_relief`: it cuts a picture into pixel stairs.
4. Run `tools/publish_model.slarp name [act]`. It writes `modellen/name.glb`.
   Never edit that file; publish again. `tools/toon_model.slarp name out.png`
   shows it as the game does, by moon and fire; `LICHT=werk` gives a plain
   light to judge its shape.
5. In a level, add a `model` and name it. For a thing of the match, such as a tower
   or a spirit, name the model in its document in `wereld/waarden/`, with a simple
   shape for the collisions; a `model` in a level does not move.

The user may also edit a `.crocotile` file in Crocotile itself. Read the newest
revision again before changing it. The older box pieces (`blok`, `toren`, `huis`)
stay for blocking out levels. You may replace one with a model when the task touches it;
ask before replacing many.
