# Colvekerels

Game, blend of gold-with-friends, bloons td6, with specs of mindustry and movement-/class-shooters (tf2)

Inspiration and ideas can be found in ./docs/rough-ideas.md

Systems and assets should be usable/changable from the editor so make parameters and placement available in the editor.

## The look: docs/design.md

`docs/design.md` is the art direction ("de Kijkdoos"): a hand-painted wooden
toy town of old Holland, lit and filmed like a miniature. Read it before you
make or change anything a player can see: a model, a shader, a light, an
effect, a screen, a picture. Its short form:

- Nothing shows pixels, texels or a grid. Shapes are angular, colour is soft.
- A level takes sky, sun, mist, grade and lens from one hour in `sfeer/`,
  instanced as `Licht`. Nothing else brings a sky or a sun.
- Light is amber (ours) or zeevonk cyan (the spirits') and nothing else.
- Colours come from the palette in `docs/design.md` and `sfeer/palet.gd`.
- Text is ink on paper: the one theme and the fonts in `sfeer/papier/`.
- Horror is what the picture loses (warmth, colour, lamps, sight), never
  gore. The first campaign stays tame.

Before you say a visual change is done: `tools/keur_stijl.py` prints no
failure, and you have opened the sheet of `tools/toon_sfeer.sh` and compared
it with `docs/stijl/`. After changing `sfeer/model_materiaal.gd` run
`tools/herimporteer_modellen.sh`; after changing how models look,
`tools/maak_plaatjes.sh`.

## 3D models: Crocotile first

Crocotile is the primary way to make any 3D model here. Use the `crocotile`
MCP server (Crocbrain) and the `crocotile-3d` skill, not Sculta, not
hand-written meshes and not new boxes in GDScript. Use Sculta only when the
user asks for it. If Crocotile cannot make something, say so before using
another tool.

1. Model in `art/`, the server's workspace. Name files `name-01.crocotile`,
   `name-02.crocotile` and so on; every change is a new revision. Use
   lowercase Dutch names with `_` between words.
2. One unit is one metre, Y is up, the front faces +Z and the origin is the
   middle of the footprint, on the ground. Start with `tile_size` 16 and
   `base_unit` 16. Follow the art direction in `docs/design.md`.
3. Look at it with `scene_preview` from the front and at three quarters, then
   run `scene_check`.
4. Run `tools/publish_model.sh name [act]`. It writes `modellen/name.glb`.
   Never edit that file; publish again.
5. In a level, add a `Model` piece and pick the `.glb`. In a module, instance
   the `.glb` under the body and give the body a simple collision shape;
   `Model` is for things that do not move.

The user may also edit a `.crocotile` file in Crocotile itself. Read the newest
revision again before changing it. The older box pieces in `bouwdoos/` stay for
blocking out levels; replace them only when asked.
