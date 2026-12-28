@tool
class_name Veld
extends StaticBody3D
## The ground of a level: one big field of grass. It wears to bare earth beside
## every `Pad` and sinks along every `Sloot` in the same level, so drawing a
## road or a stream is all it takes; the field follows when they change.
## Its origin is the middle of the field, at ground height (y = 0).
##
## It is flat until the level holds a `Landvorm`: a `Heuvel`, a `Dijk`, a
## `Golving`. Then it takes their shape, makes every `Pad` that follows the
## ground level across, and tells that road how high it lies. Water still cuts
## into whatever lies there.
##
##   ground_at(point) -> float   how high the ground lies there, in the world
##   rebuilt                     sent when the ground was made anew
##
## Grass, earth and mud are painted by a shader in soft washes; the Colours
## group sets the tones and how they lie.
##
## A `boggy` field is in group "drassig": a kolver that stands on it sinks in,
## except where a piece in group "vaste_grond" (a `Plein`, a firm `Straat`)
## covers it.
##
## A boggy field also lays a low mist over the bog, so a player sees where
## walking is slow: one flat sheet that looks like a few thin veils above each
## other, drawn by veennevel.gdshader. It reads a map of the bog (how far each
## place lies from firm ground and open water), so it ends softly there. The
## map is made with the field and follows when a road, a stream or a firm
## piece moves in the editor. A headless host builds none. Its look is the
## Mist group.
##
##   stir(points)   where kolvers wade this frame (world places): the mist
##                  twists, parts and lights up there and closes behind them.
##                  Call it every frame; without a call it settles.
##   mist_at(point) -> float   how much mist may lie there: 0 none, 1 all

signal rebuilt

const PAD_GROUP := &"pad"
## The render layer of flat ground, and its only one. The sun throws a shadow of
## it, a lamp does not (`sfeer/beeld/beeld.gd`): it is one mesh, which every
## lamp would draw again up to six times for shadows that nobody sees.
const GROUND_LAYER := 1 << 11
const LAND_GROUP := &"landvorm"
const FIELD_GROUP := &"veld"
const DECK_GROUP := &"dek"
const SLOOT_GROUP := &"sloot"
const BOG_GROUP := &"drassig"
const FIRM_GROUP := &"vaste_grond"
const WATER_GROUP := &"water"
const SHADER := preload("res://bouwdoos/veld.gdshader")
## For land with hills or sand: the same paint, laid along the slope.
const LAND_SHADER := preload("res://bouwdoos/landschap.gdshader")
const MIST_SHADER := preload("res://bouwdoos/veennevel.gdshader")
## The clouds the veils are drawn from: a resource to tune in the editor.
const MIST_NOISE := preload("res://bouwdoos/veennevel_ruis.tres")
## Metres between the points of the map of the bog.
const MIST_PITCH := 1.0
## The map tells the distance to the edge of the bog up to this many metres.
const MIST_METRES := 8.0
## Metres from the last place without mist at which the mist begins.
const MIST_MARGIN := 0.6
## As many kolvers stir the mist at once as the shader has room for.
const MAX_STIRS := 8
## Two places further apart than this are not the same kolver a frame later.
const STIR_JUMP := 2.0
## The side of the squares a field with hills is drawn in, in metres.
const BLOCK := 24.0

## One kolver in the mist, seen from above, in the world.
class Stir:
	var at := Vector2.ZERO
	## The end of its wake, dragged along behind.
	var tail := Vector2.ZERO
	var strength := 0.0
	## Whether it still wades this frame.
	var wading := false

## Width (x) and depth (z) of the field, in whole metres.
@export var size := Vector2i(140, 120):
	set(value):
		size = Vector2i(maxi(value.x, 2), maxi(value.y, 2))
		_queue_rebuild()
## Distance between the points of the ground's mesh. Smaller is smoother
## banks and more triangles. Collision has a point per metre, or on land with
## hills one for every point of the mesh.
@export_range(0.25, 2.0, 0.25) var cell := 0.5:
	set(value):
		cell = value
		_queue_rebuild()
## Metres of trodden earth beside a road, on each side.
@export_range(0.0, 8.0, 0.1) var wear_width := 2.2:
	set(value):
		wear_width = value
		_queue_rebuild()
## Where a road crosses a stream the ground under the road stays up, like a
## dam with a culvert, so the road stays level.
@export var dam_under_roads := true:
	set(value):
		dam_under_roads = value
		_queue_rebuild()
## A hole in the middle, x by z metres, where no ground is made: for a
## coarse far field around a fine one that lies in the hole.
@export var hole := Vector2.ZERO:
	set(value):
		hole = value
		_queue_rebuild()
## Off: nothing collides with it, as for a far field outside the walls.
@export var solid := true:
	set(value):
		solid = value
		_queue_rebuild()
## On: the field is a bog that holds a kolver fast, outside the firm pieces.
@export var boggy := false:
	set(value):
		boggy = value
		if boggy:
			add_to_group(BOG_GROUP)
		elif is_in_group(BOG_GROUP):
			remove_from_group(BOG_GROUP)
		_queue_mist()
## Rebuilds the field after a road or stream was moved, should it miss it.
@export_tool_button("Opnieuw bouwen") var rebuild_button := _rebuild

@export_group("Mist")
## On: a low mist lies on the bog of a `boggy` field and stops where the
## ground is firm.
@export var mist := true:
	set(value):
		mist = value
		_queue_mist()
## The colour of the veils on top, where the sky lights them.
@export var mist_colour := Color("4a546c"):
	set(value):
		mist_colour = value
		_apply_mist()
## The colour of the veils low down, in the folds.
@export var mist_deep_colour := Color("2c3350"):
	set(value):
		mist_deep_colour = value
		_apply_mist()
## How much the mist hides: 0 clear, 1 milk.
@export_range(0.0, 1.0, 0.01) var mist_thickness := 0.17:
	set(value):
		mist_thickness = value
		_apply_mist()
## How high the top veil floats above the field, in metres. A deck's top is
## 0.5 m up.
@export_range(0.1, 3.0, 0.05) var mist_height := 0.7:
	set(value):
		mist_height = value
		_queue_mist()
## Metres over which the mist comes up from the edge of the bog.
@export_range(0.1, 7.0, 0.1) var mist_edge := 3.5:
	set(value):
		mist_edge = value
		_apply_mist()
## Metres from the camera within which the mist thins, so it never blinds a
## player who wades in it.
@export_range(0.0, 20.0, 0.1) var mist_clear_near := 3.0:
	set(value):
		mist_clear_near = value
		_apply_mist()
@export_subgroup("Glow")
## The colour of the light in the mist. The bog is the spirits', so it is
## their zeevonk, far dimmer than a spirit (docs/design.md, the horror ladder).
@export var mist_glow_colour := Color("59e0d0"):
	set(value):
		mist_glow_colour = value
		_apply_mist()
## How strongly the mist gives light. Keep it dimmer than a spirit.
@export_range(0.0, 4.0, 0.01) var mist_glow := 0.05:
	set(value):
		mist_glow = value
		_apply_mist()
## How bright the lights are that wander underneath, next to the glow.
@export_range(0.0, 4.0, 0.05) var mist_glow_wisps := 1.0:
	set(value):
		mist_glow_wisps = value
		_apply_mist()
@export_subgroup("Veils")
## Metres from one fold of a veil to the next.
@export_range(1.0, 40.0, 0.5) var mist_veil_size := 12.0:
	set(value):
		mist_veil_size = value
		_apply_mist()
## How fast the veils fold through each other: 0 still, 1 slow.
@export_range(0.0, 10.0, 0.1) var mist_veil_speed := 1.0:
	set(value):
		mist_veil_speed = value
		_apply_mist()
## Which way the mist drifts and how fast, in metres per second (x, z).
@export var mist_drift := Vector2(0.12, 0.05):
	set(value):
		mist_drift = value
		_apply_mist()
@export_subgroup("Stir")
## How strongly the mist reacts to a kolver that wades: 0 not at all.
@export_range(0.0, 2.0, 0.05) var mist_stir := 1.0:
	set(value):
		mist_stir = value
		_apply_mist()
## How far around a kolver the mist reacts, in metres.
@export_range(0.2, 5.0, 0.1) var mist_stir_reach := 1.3:
	set(value):
		mist_stir_reach = value
		_apply_mist()
## Seconds the mist takes to close behind a kolver.
@export_range(0.1, 20.0, 0.1) var mist_stir_settle := 3.0

@export_group("Sand")
## How much of the field is sand by itself: 0 none. A `Landvorm` brings its own.
@export_range(0.0, 1.0, 0.05) var sand := 0.0:
	set(value):
		sand = value
		_queue_rebuild()
@export var sand_colour := Color("a8905f"):
	set(value):
		sand_colour = value
		_apply_colours()
@export var sand_shade := Color("6f5c40"):
	set(value):
		sand_shade = value
		_apply_colours()
@export var sand_light := Color("cdb685"):
	set(value):
		sand_light = value
		_apply_colours()
## Tufts of green in the sand: 0 none, 1 nearly overgrown.
@export_range(0.0, 1.0, 0.05) var sand_green := 0.35:
	set(value):
		sand_green = value
		_apply_colours()
## How deep the wind's ripples in the sand look. Paint only.
@export_range(0.0, 1.0, 0.05) var ripples := 0.5:
	set(value):
		ripples = value
		_apply_colours()

@export_group("Colours")
@export var grass := Color("5b7a38"):
	set(value):
		grass = value
		_apply_colours()
@export var grass_shade := Color("34522c"):
	set(value):
		grass_shade = value
		_apply_colours()
@export var grass_light := Color("7d9145"):
	set(value):
		grass_light = value
		_apply_colours()
## Dry grass, here and there in the green and along the trodden earth.
@export var hay := Color("a98c4a"):
	set(value):
		hay = value
		_apply_colours()
## Bare, trodden ground beside the roads.
@export var earth := Color("6e563c"):
	set(value):
		earth = value
		_apply_colours()
## Wet ground on the banks and the bed of the water.
@export var mud := Color("4a3d2d"):
	set(value):
		mud = value
		_apply_colours()
## How patchy the grass is: 0 even, 1 very patchy.
@export_range(0.0, 1.0, 0.05) var patchiness := 0.6:
	set(value):
		patchiness = value
		_apply_colours()
## How much dry grass shows: 0 none, 1 a parched field.
@export_range(0.0, 1.0, 0.05) var hay_amount := 0.35:
	set(value):
		hay_amount = value
		_apply_colours()
## How uneven the ground lies under the light: 0 a smooth sheet. Paint only.
@export_range(0.0, 1.0, 0.05) var relief := 0.4:
	set(value):
		relief = value
		_apply_colours()
## How much wet mud shines, so that lamps and sky lie on it.
@export_range(0.0, 1.0, 0.05) var sheen := 0.7:
	set(value):
		sheen = value
		_apply_colours()

var _material: ShaderMaterial
var _pending := false
var _watched: Array[Path3D] = []
var _watched_land: Array[Node] = []
var _has_land := false
var _watched_firm: Array[Node] = []
## The height of every point of the mesh, from the last rebuild, and how many
## points there are along x and z.
var _ground := PackedFloat32Array()
var _grid := Vector2i.ZERO
var _mist: MeshInstance3D
var _mist_material: ShaderMaterial
var _mist_pending := false
## The map of the bog as it was last made, kept for mist_at(); null until asked.
var _bog: Image
## What stirs the mist, at most MAX_STIRS, and the places told for the coming
## frame.
var _stirs: Array[Stir] = []
var _wading := PackedVector3Array()


func _enter_tree() -> void:
	add_to_group(FIELD_GROUP)


func _ready() -> void:
	set_process(false)
	_rebuild()


func _exit_tree() -> void:
	_unwatch()


func _queue_rebuild() -> void:
	if not is_inside_tree() or _pending:
		return
	_pending = true
	_rebuild.call_deferred()


func _rebuild() -> void:
	_pending = false
	if not is_inside_tree():
		return
	for child in get_children(true):
		if child.has_meta(&"bouwsel"):
			remove_child(child)
			child.queue_free()
	_mist = null

	var pads := _level_paths(PAD_GROUP)
	var slooten := _level_paths(SLOOT_GROUP)
	var land := _level_nodes(LAND_GROUP)
	if Engine.is_editor_hint():
		_watch(pads + slooten + _level_paths(DECK_GROUP), _level_nodes(FIRM_GROUP), land)
	_has_land = not land.is_empty() or sand > 0.0

	var nx := int(round(size.x / cell)) + 1
	var nz := int(round(size.y / cell)) + 1
	var count := nx * nz
	var lowering := PackedFloat32Array()
	lowering.resize(count)
	var wear := PackedFloat32Array()
	wear.resize(count)
	var wet := PackedFloat32Array()
	wet.resize(count)
	# How far each point is from the nearest road edge (negative: on the road).
	var road := PackedFloat32Array()
	road.resize(count)
	road.fill(INF)
	var to_local := global_transform.affine_inverse()
	var origin := Vector2(-size.x * 0.5, -size.y * 0.5)

	# The land before any road or water, and how sandy it is.
	var relief := PackedFloat32Array()
	relief.resize(count)
	var sandy := PackedFloat32Array()
	sandy.resize(count)
	sandy.fill(sand)
	if not land.is_empty():
		_lay_land(land, origin, nx, nz, relief, sandy, wear)
		if solid:
			_lay_roads(pads, to_local, origin, nx, nz, relief)
	elif solid:
		for pad in pads:
			if pad.has_method(&"lay_on"):
				pad.lay_on(PackedFloat32Array(), 1.0)

	for pad in pads:
		var half := float(pad.get(&"width")) * 0.5
		var near := _nearest(pad, half + wear_width + cell, to_local, origin, nx, nz)
		for index: int in near:
			var edge: float = near[index] - half
			road[index] = minf(road[index], edge)
			if wear_width > 0.0:
				wear[index] = maxf(wear[index], clampf(1.0 - edge / wear_width, 0.0, 1.0))

	for sloot in slooten:
		var reach := float(sloot.get(&"width")) * 0.5 + float(sloot.get(&"bank"))
		var near := _nearest(sloot, reach + 1.5, to_local, origin, nx, nz)
		for index: int in near:
			var d: float = near[index]
			lowering[index] = maxf(lowering[index], sloot.lowering(d))
			wet[index] = maxf(wet[index], clampf(1.0 - (d - reach) / 1.5, 0.0, 1.0))

	var heights := PackedFloat32Array()
	heights.resize(count)
	for index in count:
		var low := lowering[index]
		if dam_under_roads and low > 0.0 and road[index] < 1.5:
			low *= smoothstep(0.5, 1.5, road[index])
		heights[index] = relief[index] - low

	if solid and not land.is_empty():
		for pad in pads:
			if pad.has_method(&"lay_on") and bool(pad.get(&"wades")):
				pad.lay_on(_along(pad, 1.0, to_local, origin, nx, nz, heights), 1.0)

	_build_mesh(nx, nz, origin, heights, wear, wet, sandy)
	if solid:
		_build_collision(nx, nz, origin, heights)
	_ground = heights
	_grid = Vector2i(nx, nz)
	_bog = null
	_build_mist()
	rebuilt.emit()


## How high the ground lies under or over a place in the world, as it was last
## made. The nearest edge of the field for a place outside it.
func ground_at(point: Vector3) -> float:
	if _ground.is_empty():
		return global_position.y
	var local := global_transform.affine_inverse() * point
	return global_position.y + _height_of(_ground, _grid.x, _grid.y,
			(local.x + size.x * 0.5) / cell, (local.z + size.y * 0.5) / cell)


## A height between the points of the mesh.
func _height_of(heights: PackedFloat32Array, nx: int, nz: int, x: float, z: float) -> float:
	x = clampf(x, 0.0, nx - 1.0)
	z = clampf(z, 0.0, nz - 1.0)
	var x0 := mini(int(x), nx - 2)
	var z0 := mini(int(z), nz - 2)
	var at := z0 * nx + x0
	return lerpf(lerpf(heights[at], heights[at + 1], x - x0),
			lerpf(heights[at + nx], heights[at + nx + 1], x - x0), z - z0)


## Lays every shape of the land over the field, in the order of the scene tree.
func _lay_land(land: Array[Node], origin: Vector2, nx: int, nz: int, relief: PackedFloat32Array,
		sandy: PackedFloat32Array, wear: PackedFloat32Array) -> void:
	for node in land:
		var shape := node as Landvorm
		if shape == null or not shape.is_visible_in_tree():
			continue
		# A field is not turned when it has hills: its x and z are the world's.
		var box := shape.bounds()
		var from := box.position - Vector2(global_position.x, global_position.z) - origin
		var to := from + box.size
		for gz in range(maxi(int(floor(from.y / cell)), 0), mini(int(ceil(to.y / cell)), nz - 1) + 1):
			for gx in range(maxi(int(floor(from.x / cell)), 0), mini(int(ceil(to.x / cell)), nx - 1) + 1):
				var at := Vector3(global_position.x + origin.x + gx * cell, 0.0, global_position.z + origin.y + gz * cell)
				var found := shape.shape_at(at)
				if found.y <= 0.0:
					continue
				var index := gz * nx + gx
				var before := relief[index]
				relief[index] = shape.lay(before + global_position.y, found) - global_position.y
				if shape.meets == Landvorm.Meets.HIGHEST and relief[index] <= before:
					continue
				var paint := smoothstep(0.0, 0.35, found.y)
				if shape.meets != Landvorm.Meets.ADD or shape.sand > 0.0:
					sandy[index] = lerpf(sandy[index], shape.sand, paint)
				wear[index] = maxf(wear[index], shape.worn * paint)


## Makes the ground level across every road that follows it, and tells the road
## how high it lies.
func _lay_roads(pads: Array[Path3D], to_local: Transform3D, origin: Vector2, nx: int, nz: int,
		relief: PackedFloat32Array) -> void:
	const STEP := 1.0
	var roads: Array[Path3D] = []
	for pad in pads:
		if pad.has_method(&"lay_on") and bool(pad.get(&"follows_ground")) and pad.curve != null and pad.curve.point_count > 1:
			roads.append(pad)
	for pad in roads:
		var rise := _along(pad, STEP, to_local, origin, nx, nz, relief)
		# Two passes of a running mean: no kink where a slope begins.
		for turn in 2:
			rise = _evened(rise, int(round(float(pad.get(&"even_out")) * 0.5 / STEP)))
		var decks := _decks_under(pad, STEP)
		for index: int in decks:
			rise[index] = decks[index]
		pad.lay_on(rise, STEP)
		var half := float(pad.get(&"width")) * 0.5 + cell
		var shoulder := float(pad.get(&"shoulder"))
		var along := {}
		var near := _nearest(pad, half + shoulder, to_local, origin, nx, nz, along)
		for index: int in near:
			# The land under a bridge stays as it is.
			if decks.has(int(along[index] / STEP)) or decks.has(int(along[index] / STEP) + 1):
				continue
			relief[index] = lerpf(pad.rise_at(along[index]), relief[index],
					smoothstep(half, half + shoulder, near[index]))
	# Where roads run together the last one laid counts: read them all again.
	for pad in roads:
		var rise := _along(pad, STEP, to_local, origin, nx, nz, relief)
		var decks := _decks_under(pad, STEP)
		for index: int in decks:
			rise[index] = decks[index]
		pad.lay_on(rise, STEP)


## Where a road runs over a deck (a bridge, a jetty: group "dek", `deck_at`):
## index of the step along it -> how high the deck lies above the drawn line.
func _decks_under(pad: Path3D, step: float) -> Dictionary:
	var out := {}
	var lane := int(pad.get(&"lane")) if pad.get(&"lane") != null else -1
	var decks := _level_nodes(DECK_GROUP).filter(func(deck: Node) -> bool:
		return not deck.has_method(&"carries") or bool(deck.call(&"carries", lane)))
	if decks.is_empty():
		return out
	for index in int(ceil(pad.curve.get_baked_length() / step)) + 1:
		var p := pad.global_transform * pad.curve.sample_baked(index * step, true)
		for deck in decks:
			var top: float = deck.call(&"deck_at", p)
			if not is_nan(top):
				out[index] = maxf(out.get(index, -INF), top - p.y)
	return out


## The height of the land above a road's drawn line, every `step` metres.
func _along(pad: Path3D, step: float, to_local: Transform3D, origin: Vector2, nx: int, nz: int,
		relief: PackedFloat32Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var space := to_local * pad.global_transform
	for index in int(ceil(pad.curve.get_baked_length() / step)) + 1:
		var p := space * pad.curve.sample_baked(index * step, true)
		out.append(_height_of(relief, nx, nz, (p.x - origin.x) / cell, (p.z - origin.y) / cell) - p.y)
	return out


func _evened(values: PackedFloat32Array, reach: int) -> PackedFloat32Array:
	if reach < 1:
		return values
	var out := PackedFloat32Array()
	out.resize(values.size())
	for index in values.size():
		# As far to one side as to the other, so the ends stay where they are.
		var span := mini(reach, mini(index, values.size() - 1 - index))
		var total := 0.0
		for near in range(index - span, index + span + 1):
			total += values[near]
		out[index] = total / (span * 2 + 1)
	return out


## How much mist may lie at a place in the world, seen from above: 0 where the
## ground is firm, under open water or off the field, 1 well inside the bog.
## The veils drift within that. 0 unless the field is boggy with `mist` on.
func mist_at(point: Vector3) -> float:
	if _bog == null:
		var mask := _bog_mask()
		if mask == null:
			return 0.0
		_bog = _bog_map(mask)
	var uv := _map_from_field() * (global_transform.affine_inverse() * point)
	if uv.x < 0.0 or uv.x > 1.0 or uv.z < 0.0 or uv.z > 1.0:
		return 0.0
	# Between four texels, as the shader reads it.
	var x := clampf(uv.x * _bog.get_width() - 0.5, 0.0, _bog.get_width() - 1.0)
	var y := clampf(uv.z * _bog.get_height() - 0.5, 0.0, _bog.get_height() - 1.0)
	var x0 := int(x)
	var y0 := int(y)
	var x1 := mini(x0 + 1, _bog.get_width() - 1)
	var y1 := mini(y0 + 1, _bog.get_height() - 1)
	var near := lerpf(_bog.get_pixel(x0, y0).r, _bog.get_pixel(x1, y0).r, x - x0)
	var far := lerpf(_bog.get_pixel(x0, y1).r, _bog.get_pixel(x1, y1).r, x - x0)
	return smoothstep(0.0, mist_edge, lerpf(near, far, y - y0) * MIST_METRES - MIST_MARGIN)


## Where kolvers wade this frame, in the world. The mist reacts there; places
## off this field are left alone.
func stir(points: PackedVector3Array) -> void:
	if _mist == null or (points.is_empty() and _stirs.is_empty()):
		return
	_wading = points
	set_process(true)


## The bog seen from above, one texel per `MIST_PITCH`: white where a kolver
## would sink in, black where the ground is firm, under open water or in the
## hole. Null unless the field is boggy with `mist` on.
func _bog_mask() -> Image:
	if not (boggy and mist) or _ground.is_empty() or not is_inside_tree():
		return null
	var step := maxi(int(round(MIST_PITCH / cell)), 1)
	var width := (_grid.x - 1) / step + 1
	var depth := (_grid.y - 1) / step + 1
	var firm := _level_nodes(FIRM_GROUP)
	var waters: Array[Array] = []
	for water in _level_nodes(WATER_GROUP):
		waters.append([water.global_transform.affine_inverse(), Vector2(water.get(&"size")) * 0.5])
	var origin := Vector2(-size.x * 0.5, -size.y * 0.5)
	var in_hole := hole.x > 0.0 and hole.y > 0.0
	var data := PackedByteArray()
	data.resize(width * depth)
	for j in depth:
		for i in width:
			var gx := i * step
			var gz := j * step
			var local := Vector3(origin.x + gx * cell, _ground[gz * _grid.x + gx], origin.y + gz * cell)
			if in_hole and absf(local.x) <= hole.x * 0.5 and absf(local.z) <= hole.y * 0.5:
				continue
			var at := global_transform * local
			if _is_firm(at, firm) or _under_water(at, waters):
				continue
			data[j * width + i] = 255
	return Image.create_from_data(width, depth, false, Image.FORMAT_L8, data)


func _is_firm(point: Vector3, firm: Array[Node]) -> bool:
	for piece in firm:
		if piece.has_method(&"covers") and bool(piece.call(&"covers", point)):
			return true
	return false


## True when a `Water` sheet lies over the point: open water.
func _under_water(point: Vector3, waters: Array[Array]) -> bool:
	for water in waters:
		var local: Vector3 = water[0] * point
		var half: Vector2 = water[1]
		if local.y < 0.0 and absf(local.x) <= half.x and absf(local.z) <= half.y:
			return true
	return false


## The mask as distances: for each texel how far it lies from the nearest place
## without mist, 0 to 1 over MIST_METRES. Off the field counts as without.
func _bog_map(mask: Image) -> Image:
	var width := mask.get_width()
	var depth := mask.get_height()
	var bog := mask.get_data()
	var row := width + 2
	var steps := PackedFloat32Array()
	steps.resize(row * (depth + 2))
	for j in depth:
		for i in width:
			if bog[j * width + i] != 0:
				steps[(j + 1) * row + i + 1] = INF
	# Two sweeps, each reaching for the neighbours already done.
	for j in range(1, depth + 1):
		for i in range(1, width + 1):
			var at := j * row + i
			if steps[at] > 0.0:
				steps[at] = minf(minf(steps[at - 1], steps[at - row]) + 1.0,
						minf(steps[at - row - 1], steps[at - row + 1]) + 1.41421)
	var share := _mist_pitch() / MIST_METRES * 255.0
	for j in range(depth, 0, -1):
		for i in range(width, 0, -1):
			var at := j * row + i
			if steps[at] > 0.0:
				steps[at] = minf(steps[at], minf(minf(steps[at + 1], steps[at + row]) + 1.0,
						minf(steps[at + row + 1], steps[at + row - 1]) + 1.41421))
			bog[(j - 1) * width + i - 1] = int(minf(steps[at] * share, 255.0))
	return Image.create_from_data(width, depth, false, Image.FORMAT_L8, bog)


func _mist_pitch() -> float:
	return maxi(int(round(MIST_PITCH / cell)), 1) * cell


## The field's own space to the map of the bog: uv in x and z.
func _map_from_field() -> Transform3D:
	var pitch := _mist_pitch()
	var step := maxi(int(round(MIST_PITCH / cell)), 1)
	var width := (_grid.x - 1) / step + 1
	var depth := (_grid.y - 1) / step + 1
	return Transform3D(Basis.from_scale(Vector3(1.0 / (pitch * width), 1.0, 1.0 / (pitch * depth))),
			Vector3((0.5 + size.x * 0.5 / pitch) / width, 0.0, (0.5 + size.y * 0.5 / pitch) / depth))


func _queue_mist() -> void:
	if not is_inside_tree() or _mist_pending or _pending:
		return
	_mist_pending = true
	_build_mist.call_deferred()


## Lays the mist anew, unless nobody looks at it here.
func _build_mist() -> void:
	_mist_pending = false
	if _mist != null:
		remove_child(_mist)
		_mist.queue_free()
		_mist = null
	_bog = null
	_stirs.clear()
	if DisplayServer.get_name() != "headless":
		lay_mist()


## Makes the sheet over the bog: one flat rectangle that throws no shadow. Its
## shader does the rest. (Tests call it on a headless host.)
func lay_mist() -> void:
	var mask := _bog_mask()
	if mask == null:
		return
	_bog = _bog_map(mask)
	if _mist_material == null:
		_mist_material = ShaderMaterial.new()
		_mist_material.shader = MIST_SHADER
		_mist_material.set_shader_parameter(&"noise", MIST_NOISE)
	_mist_material.set_shader_parameter(&"bog", ImageTexture.create_from_image(_bog))
	_mist_material.set_shader_parameter(&"bog_metres", MIST_METRES)
	_mist_material.set_shader_parameter(&"bog_margin", MIST_MARGIN)
	_mist_material.set_shader_parameter(&"bog_from_world",
			Projection(_map_from_field() * global_transform.affine_inverse()))

	var plane := PlaneMesh.new()
	plane.size = Vector2(size)
	_mist = MeshInstance3D.new()
	_mist.name = "Veennevel"
	_mist.mesh = plane
	_mist.material_override = _mist_material
	_mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mist.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	# The shader places the sheet's height.
	_mist.custom_aabb = AABB(Vector3(-size.x * 0.5, 0.0, -size.y * 0.5), Vector3(size.x, mist_height, size.y))
	# Both see-through: the mist is drawn after the water, from any side.
	for water in _level_nodes(WATER_GROUP):
		_mist.sorting_offset = maxf(_mist.sorting_offset,
				(water as Node3D).global_position.distance_to(global_position) + mist_height + 1.0)
	_mist.set_meta(&"bouwsel", true)
	add_child(_mist, false, Node.INTERNAL_MODE_BACK)
	_apply_mist()
	_apply_stirs()


## Puts the Mist group's look on the mist that is laid.
func _apply_mist() -> void:
	if _mist == null:
		return
	_mist_material.set_shader_parameter(&"colour", mist_colour)
	_mist_material.set_shader_parameter(&"deep", mist_deep_colour)
	_mist_material.set_shader_parameter(&"glow_colour", mist_glow_colour)
	_mist_material.set_shader_parameter(&"glow", mist_glow)
	_mist_material.set_shader_parameter(&"wisps", mist_glow_wisps)
	_mist_material.set_shader_parameter(&"thickness", mist_thickness)
	_mist_material.set_shader_parameter(&"top", mist_height)
	_mist_material.set_shader_parameter(&"edge", mist_edge)
	_mist_material.set_shader_parameter(&"clear_near", mist_clear_near)
	_mist_material.set_shader_parameter(&"veil_size", mist_veil_size)
	_mist_material.set_shader_parameter(&"veil_speed", mist_veil_speed)
	_mist_material.set_shader_parameter(&"drift", mist_drift)
	_mist_material.set_shader_parameter(&"stir_amount", mist_stir)
	_mist_material.set_shader_parameter(&"stir_reach", mist_stir_reach)


## Runs only while something stirs the mist: carries each stir along with its
## kolver, drags the wake after it and lets go of what no longer wades.
func _process(delta: float) -> void:
	var to_field := global_transform.affine_inverse()
	var settle := 1.0 - exp(-delta * 3.0 / mist_stir_settle)
	for one in _stirs:
		one.wading = false
	for point in _wading:
		var local := to_field * point
		if absf(local.x) > size.x * 0.5 or absf(local.z) > size.y * 0.5:
			continue
		var one := _stir_near(Vector2(point.x, point.z))
		if one != null:
			one.at = Vector2(point.x, point.z)
			one.wading = true
	_wading = PackedVector3Array()
	for index in range(_stirs.size() - 1, -1, -1):
		var one := _stirs[index]
		one.tail = one.tail.lerp(one.at, settle)
		one.strength = move_toward(one.strength, 1.0, delta * 2.0) if one.wading \
				else move_toward(one.strength, 0.0, delta / mist_stir_settle)
		if one.strength <= 0.0:
			_stirs.remove_at(index)
	_apply_stirs()
	if _stirs.is_empty():
		set_process(false)


## The stir that was nearest to a place and is not taken this frame, or a new
## one. Null when there is no room for another.
func _stir_near(place: Vector2) -> Stir:
	var found: Stir = null
	var nearest := STIR_JUMP
	for one in _stirs:
		if not one.wading and place.distance_to(one.at) < nearest:
			found = one
			nearest = place.distance_to(one.at)
	if found == null and _stirs.size() < MAX_STIRS:
		found = Stir.new()
		found.tail = place
		_stirs.append(found)
	return found


func _apply_stirs() -> void:
	if _mist == null:
		return
	var places := PackedVector4Array()
	places.resize(MAX_STIRS)
	var strengths := PackedFloat32Array()
	strengths.resize(MAX_STIRS)
	for index in _stirs.size():
		var one := _stirs[index]
		places[index] = Vector4(one.at.x, one.at.y, one.tail.x, one.tail.y)
		strengths[index] = one.strength
	_mist_material.set_shader_parameter(&"stir_place", places)
	_mist_material.set_shader_parameter(&"stir_strength", strengths)
	_mist_material.set_shader_parameter(&"stirs", _stirs.size())


## Every grid point within `reach` of the path's middle line, seen from
## above: grid index -> distance. `along`, when given, gets for each how far
## along the path that nearest place is.
func _nearest(path: Path3D, reach: float, to_local: Transform3D, origin: Vector2, nx: int, nz: int, along: Variant = null) -> Dictionary:
	var best := {}
	if path.curve == null or path.curve.point_count < 2:
		return best
	var length := path.curve.get_baked_length()
	var step := cell * 0.5
	var span := int(ceil(reach / cell))
	var space := to_local * path.global_transform
	var distance := 0.0
	while distance <= length:
		var p := space * path.curve.sample_baked(distance, true)
		var cx := int(round((p.x - origin.x) / cell))
		var cz := int(round((p.z - origin.y) / cell))
		for gz in range(maxi(cz - span, 0), mini(cz + span, nz - 1) + 1):
			for gx in range(maxi(cx - span, 0), mini(cx + span, nx - 1) + 1):
				var d := Vector2(origin.x + gx * cell - p.x, origin.y + gz * cell - p.z).length()
				if d > reach:
					continue
				var index := gz * nx + gx
				if d < float(best.get(index, INF)):
					best[index] = d
					if along != null:
						along[index] = distance
		distance += step
	return best


func _build_mesh(nx: int, nz: int, origin: Vector2, heights: PackedFloat32Array, wear: PackedFloat32Array, wet: PackedFloat32Array, sandy: PackedFloat32Array) -> void:
	var count := nx * nz
	var vertices := PackedVector3Array()
	vertices.resize(count)
	var normals := PackedVector3Array()
	normals.resize(count)
	var colors := PackedColorArray()
	colors.resize(count)
	for gz in nz:
		for gx in nx:
			var index := gz * nx + gx
			vertices[index] = Vector3(origin.x + gx * cell, heights[index], origin.y + gz * cell)
			var left := heights[gz * nx + maxi(gx - 1, 0)]
			var right := heights[gz * nx + mini(gx + 1, nx - 1)]
			var back := heights[maxi(gz - 1, 0) * nx + gx]
			var front := heights[mini(gz + 1, nz - 1) * nx + gx]
			normals[index] = Vector3(left - right, 2.0 * cell, back - front).normalized()
			colors[index] = Color(wear[index], wet[index], sandy[index], 1.0)
	var indices := PackedInt32Array()
	indices.resize((nx - 1) * (nz - 1) * 6)
	var at := 0
	var hole_x := hole.x * 0.5
	var hole_z := hole.y * 0.5
	for gz in nz - 1:
		for gx in nx - 1:
			if hole_x > 0.0 and hole_z > 0.0:
				var x0 := absf(origin.x + gx * cell)
				var x1 := absf(origin.x + (gx + 1) * cell)
				var z0 := absf(origin.y + gz * cell)
				var z1 := absf(origin.y + (gz + 1) * cell)
				if maxf(x0, x1) <= hole_x and maxf(z0, z1) <= hole_z:
					continue
			var a := gz * nx + gx
			var b := a + 1
			var c := a + nx
			var d := c + 1
			indices[at] = a
			indices[at + 1] = b
			indices[at + 2] = c
			indices[at + 3] = b
			indices[at + 4] = d
			indices[at + 5] = c
			at += 6
	indices.resize(at)
	if _material == null:
		_material = ShaderMaterial.new()
	_material.shader = LAND_SHADER if _has_land else SHADER
	_apply_colours()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	if not _has_land:
		_show_mesh(arrays)
		return
	for part in _in_blocks(arrays, origin):
		_show_mesh(part)


func _show_mesh(arrays: Array) -> void:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _material)
	var visual := MeshInstance3D.new()
	if not _has_land:
		visual.layers = GROUND_LAYER
	visual.mesh = mesh
	visual.set_meta(&"bouwsel", true)
	add_child(visual, false, Node.INTERNAL_MODE_BACK)


## The same mesh in squares of BLOCK metres. A big field with fine cells is a
## lot to draw, and every fire that throws shadows draws it again; in squares
## it only draws those it shines on.
func _in_blocks(arrays: Array, origin: Vector2) -> Array[Array]:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var squares := {}
	for first in range(0, indices.size(), 6):
		var corner := vertices[indices[first]]
		var square := Vector2i(int((corner.x - origin.x) / BLOCK), int((corner.z - origin.y) / BLOCK))
		if not squares.has(square):
			squares[square] = []
		(squares[square] as Array).append(first)
	var parts: Array[Array] = []
	for square: Vector2i in squares:
		var place := {}
		var part_vertices := PackedVector3Array()
		var part_normals := PackedVector3Array()
		var part_colors := PackedColorArray()
		var part_indices := PackedInt32Array()
		for first: int in squares[square]:
			for n in 6:
				var index := indices[first + n]
				if not place.has(index):
					place[index] = part_vertices.size()
					part_vertices.append(vertices[index])
					part_normals.append(normals[index])
					part_colors.append(colors[index])
				part_indices.append(place[index])
		var part := []
		part.resize(Mesh.ARRAY_MAX)
		part[Mesh.ARRAY_VERTEX] = part_vertices
		part[Mesh.ARRAY_NORMAL] = part_normals
		part[Mesh.ARRAY_COLOR] = part_colors
		part[Mesh.ARRAY_INDEX] = part_indices
		parts.append(part)
	return parts


## A height field with one point per metre, sampled from the mesh's points. On
## land with hills it has every point of the mesh, so feet and balls touch the
## slope that is drawn.
func _build_collision(nx: int, nz: int, origin: Vector2, heights: PackedFloat32Array) -> void:
	var step := cell if _has_land else 1.0
	var width := nx if _has_land else size.x + 1
	var depth := nz if _has_land else size.y + 1
	var data := PackedFloat32Array()
	data.resize(width * depth)
	for z in depth:
		for x in width:
			var gx := clampi(int(round(x * step / cell)), 0, nx - 1)
			var gz := clampi(int(round(z * step / cell)), 0, nz - 1)
			data[z * width + x] = heights[gz * nx + gx] / step
	var shape := HeightMapShape3D.new()
	shape.map_width = width
	shape.map_depth = depth
	shape.map_data = data
	var collider := CollisionShape3D.new()
	collider.shape = shape
	# The height field is centred on its middle point.
	collider.position = Vector3(origin.x + size.x * 0.5, 0.0, origin.y + size.y * 0.5)
	# A height field has a point per metre of its own; even in all directions,
	# as Jolt wants it, it shrinks to the mesh's points.
	collider.scale = Vector3.ONE * step
	collider.set_meta(&"bouwsel", true)
	add_child(collider, false, Node.INTERNAL_MODE_BACK)


func _apply_colours() -> void:
	if _material == null:
		return
	_material.set_shader_parameter(&"grass", grass)
	_material.set_shader_parameter(&"grass_shade", grass_shade)
	_material.set_shader_parameter(&"grass_light", grass_light)
	_material.set_shader_parameter(&"earth", earth)
	_material.set_shader_parameter(&"mud", mud)
	_material.set_shader_parameter(&"patchiness", patchiness)
	_material.set_shader_parameter(&"hay", hay)
	_material.set_shader_parameter(&"hay_amount", hay_amount)
	_material.set_shader_parameter(&"relief", relief)
	_material.set_shader_parameter(&"sheen", sheen)
	if _has_land:
		_material.set_shader_parameter(&"sand", sand_colour)
		_material.set_shader_parameter(&"sand_shade", sand_shade)
		_material.set_shader_parameter(&"sand_light", sand_light)
		_material.set_shader_parameter(&"sand_green", sand_green)
		_material.set_shader_parameter(&"ripples", ripples)


## The paths of one group that belong to the same level as this field.
func _level_paths(group: StringName) -> Array[Path3D]:
	var found: Array[Path3D] = []
	for node in _level_nodes(group):
		if node is Path3D:
			found.append(node)
	return found


## The nodes of one group that belong to the same level as this field.
func _level_nodes(group: StringName) -> Array[Node]:
	var found: Array[Node] = []
	var root: Node = owner if owner != null else get_parent()
	if root == null:
		return found
	for node in get_tree().get_nodes_in_group(group):
		if root == node or root.is_ancestor_of(node):
			found.append(node)
	return found


## In the editor: rebuild when a road or stream is redrawn, and lay the mist
## again when a firm piece moves or changes.
func _watch(paths: Array[Path3D], firm: Array[Node], land: Array[Node]) -> void:
	_unwatch()
	for shape in land:
		shape.connect(&"changed_shape", _queue_rebuild)
		_watched_land.append(shape)
	for path in paths:
		if not path.curve_changed.is_connected(_queue_rebuild):
			path.curve_changed.connect(_queue_rebuild)
		_watched.append(path)
	for piece in firm:
		if piece.has_signal(&"ground_changed") and not piece.is_connected(&"ground_changed", _queue_mist):
			piece.connect(&"ground_changed", _queue_mist)
			_watched_firm.append(piece)


func _unwatch() -> void:
	for path in _watched:
		if is_instance_valid(path) and path.curve_changed.is_connected(_queue_rebuild):
			path.curve_changed.disconnect(_queue_rebuild)
	_watched.clear()
	for shape in _watched_land:
		if is_instance_valid(shape) and shape.is_connected(&"changed_shape", _queue_rebuild):
			shape.disconnect(&"changed_shape", _queue_rebuild)
	_watched_land.clear()
	for piece in _watched_firm:
		if is_instance_valid(piece) and piece.is_connected(&"ground_changed", _queue_mist):
			piece.disconnect(&"ground_changed", _queue_mist)
	_watched_firm.clear()
