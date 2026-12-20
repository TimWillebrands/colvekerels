# Colvekerels

Game, blend of gold-with-friends, bloons td6, with specs of mindustry and movement-/class-shooters (tf2)

Inspiration and ideas can be found in ./docs/rough-ideas.md

Systems and assets should be usable/changable from the editor so make parameters and placement available in the editor.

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
