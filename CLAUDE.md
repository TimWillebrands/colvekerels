# Colvekerels

Game, blend of gold-with-friends, bloons td6, with specs of mindustry and movement-/class-shooters (tf2)

Inspiration and ideas can be found in ./docs/rough-ideas.md

Systems and assets should be usable/changable from the editor so make parameters and placement available in the editor.

## The rules: docs/kern.md

Rules and numbers of the game belong in the core in `slarp/`; GDScript is the
shell around it. Read `docs/kern.md` before you write or change a rule.

## The look: docs/design.md

`docs/design.md` is the art direction ("het Zwarte Veen"): a grim marsh town
of old Holland, low-poly and painted in coarse texels like a dark-fantasy
shooter of the late nineties (Graven is the model), lit like a game of today.
Read it before you make or change anything a player can see: a model, a
shader, a light, an effect, a screen, a picture. Its short form:

- Paint shows grains (64 texels a metre, unfiltered), never blocks: no
  16-pixel grid, no flat tile, no blur. The importer makes the paint.
- Shapes are low-poly, never voxels: round things are turned (`lathe`), posts
  lean, roofs sag. No stair of little cubes, no figure made of plain boxes.
- A level takes sky, sun or moon, mist, grade and lens from one hour in
  `sfeer/`, instanced as `Licht`. Nothing else brings a sky or a sun.
- Light is fire (amber, ours), zeevonk (cyan, the spirits') or the moon, and
  nothing else. Fire moves and throws shadows: give a fire light
  `sfeer/vuurlicht.gd`.
- The world is dark and black is allowed; light makes islands in it.
- Colours come from the palette in `docs/design.md` and `sfeer/palet.gd`.
- Text is ink on old paper: the one theme and the fonts in `sfeer/papier/`.
- The macabre is welcome (bone, rot, hollow eyes), gore is not. The first
  campaign stays tame.

Before you say a visual change is done: `tools/keur_stijl.slarp` prints no
failure, and you have opened the sheet of `tools/toon_sfeer.slarp` and compared
it with `docs/stijl/`. After changing `sfeer/model_materiaal.gd` run
`tools/herimporteer_modellen.slarp`; after changing how models look,
`tools/maak_plaatjes.slarp`.

## 3D models: Crocotile first

Crocotile is the default for 3D models: the `crocotile` MCP server (Crocbrain)
with the `crocotile-3d` skill. Another tool is fine when it suits the job
better. Choose it yourself, and say in a line what you used and why:

- **Sculta** (the `sculta` MCP server and skill): for shapes that are awkward
  in tiles, such as cuts, lofts, bent tubes and gears, and for quick studies of
  a shape. Z is up in its scripts; check which way the `.glb` stands.
- **Meshes from code**: for shapes that must follow the game or a parameter in
  the editor. Boxes in GDScript are fine for blocking out and tests.

`docs/design.md` holds whatever the tool. A Sculta model does not fit the
pipeline by itself yet: without a 16-pixel atlas the importer gives it flat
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
   `base_unit` 16: the importer counts on them. Follow the art direction in `docs/design.md`.
3. Look at it with `scene_preview` from the front and at three quarters, then
   run `scene_check`. `tools/croc.slarp` scripts a build (boards, turned parts,
   brushes with square texels) and makes a sheet of four views. Do not use
   `sprite_relief`: it cuts a picture into pixel stairs.
4. Run `tools/publish_model.slarp name [act]`. It writes `modellen/name.glb`.
   Never edit that file; publish again. `tools/toon_model.slarp name out.png`
   shows it as the game does, by moon and fire; `LICHT=werk` gives a plain
   light to judge its shape.
5. In a level, add a `Model` piece and pick the `.glb`. In a module, instance
   the `.glb` under the body and give the body a simple collision shape;
   `Model` is for things that do not move.

The user may also edit a `.crocotile` file in Crocotile itself. Read the newest
revision again before changing it. The older box pieces in `bouwdoos/` stay for
blocking out levels. You may replace one with a model when the task touches it;
ask before replacing many.
