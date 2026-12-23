extends "res://modules/kolvers/figuur.gd"
## A kolver's doll: a turned wooden figure that starts out as a blank and takes
## shape as its player grows. It is the root of figuren/pop.tscn, an inherited
## scene of modellen/kolver_pop.glb (art/kolver_pop-NN.crocotile), and of the
## scenes of the classes, which inherit pop.tscn and set `coat` and `kit`. It
## moves as figuur.gd says; open figuren/pop_proef.tscn and run it to see
## dolls of every class at every level side by side.
##
## kolver.gd hands it what is known of its player with show_traits():
##   level  the player's level: how far the doll has taken shape
##   face   a number; everything that makes this doll its own comes from it
##   hat    a PackedScene to wear on the head, or null
## None of them need be there. A doll nobody said anything about is a blank
## of level 1 without a hat.
##
## Taking shape, by level:
##   parts appear    `appears_at`, and `kit` for what a class wears
##   paint goes on   `painted_at`; until then a part is bare wood
##   the build goes from the blank everyone starts as to the doll's own, which
##                   it reaches at `own_shape_level`: head, nose, eyes, brows,
##                   ears, mouth, belly and limbs, each within its range under
##                   "Own shape"
## A level gained while the doll is on show pops the new parts in and lets
## paint and build flow for `change_seconds`. Everything else shows at once.
##
## The parts are the nodes of the model, by name. This script scales and
## shifts the parts (meshes), never the joints, so the clips stay as they are.
## A hat is a model whose origin is the middle of the head at `hat_line`; it
## hangs on the head joint and is as wide as the head.

## The mouths the model has; a doll shows the one its face picks. They appear
## at the level of "Mond" in `appears_at`.
const MOUTHS: Array[String] = ["Mond1", "Mond2", "Mond3", "Mond4"]
const MOUTH := "Mond"
## Only a doll whose face has one grows a moustache.
const MOUSTACHE := "Snor"
const HEAD := "Kop"
const NOSE := "Neus"
const EYES: Array[String] = ["OogL", "OogR"]
const BROWS: Array[String] = ["WenkbrauwL", "WenkbrauwR"]
const EARS: Array[String] = ["OorL", "OorR"]
const TORSO: Array[String] = ["Romp", "Riem"]
const ARMS: Array[String] = ["BovenL", "BovenR", "OnderL", "OnderR"]
const HANDS: Array[String] = ["HandL", "HandR"]
const LEGS: Array[String] = ["BeenL", "BeenR", "SchachtL", "SchachtR"]
## The paint that is the class's colour.
const COAT := "jas"

@export_group("Taking shape")
## The level at which a part appears, by the name of its node. 0 is never. A
## part that is not listed is there from the start.
@export var appears_at: Dictionary[String, int] = {
	"Neus": 2, "OogL": 2, "OogR": 2,
	"Mond": 3, "WenkbrauwL": 3, "WenkbrauwR": 3,
	"OorL": 5, "OorR": 5, "Haar": 5,
	"Kraag": 7, "Knopen": 7,
	"Snor": 9, "Gordel": 9,
	"EpauletL": 12, "EpauletR": 12, "Medaille": 15,
	"Mokerkop": 0, "Schort": 0, "Blad": 0, "Planrol": 0, "Kolfkop": 0,
	"Sjaal": 0, "SjaalVoor": 0, "SjaalAchter": 0, "SchaatsL": 0, "SchaatsR": 0,
}
## What this class wears: part -> level, read before `appears_at`.
@export var kit: Dictionary[String, int] = {}
## The level at which each paint goes on. Until then its parts are bare wood.
@export var painted_at: Dictionary[String, int] = {
	"huid": 2, "jas": 3, "broek": 4, "schoenen": 4, "haar": 5, "kraag": 7,
}
## The level at which the doll's build is wholly its own. At level 1 it is the
## blank; in between it is on its way.
@export_range(2, 30) var own_shape_level := 10
## Seconds a new part takes to pop in, and paint and build take to flow, when
## a level is gained.
@export_range(0.0, 2.0, 0.05) var change_seconds := 0.6

@export_group("Paint")
## The parts each paint covers, by the name of their node. A part no paint
## covers keeps the colours of the model.
@export var paints: Dictionary[String, PackedStringArray] = {
	"huid": PackedStringArray(["Kop", "HandL", "HandR", "OorL", "OorR", "Neus"]),
	"jas": PackedStringArray(["Romp", "BovenL", "BovenR", "OnderL", "OnderR"]),
	"broek": PackedStringArray(["Riem", "BeenL", "BeenR", "SchachtL", "SchachtR"]),
	"schoenen": PackedStringArray(["LaarsL", "LaarsR"]),
	"haar": PackedStringArray(["Haar", "WenkbrauwL", "WenkbrauwR", "Snor"]),
	"kraag": PackedStringArray(["Kraag"]),
}
## Bare wood: every painted part before its paint goes on.
@export var wood := Color("d9b98a")
## The coat. A class's scene gives it the colour of the class.
@export var coat := Color("8d8a80")
## The colours a doll picks one of with its face, per paint.
@export var colours: Dictionary[String, PackedColorArray] = {
	"huid": PackedColorArray([Color("f1c9a5"), Color("f6d7bd"), Color("e8b48c"), Color("d99a6c"), Color("c68658"), Color("a5673f")]),
	"broek": PackedColorArray([Color("3b3f4a"), Color("4a3b2e"), Color("2f3e5c"), Color("55604a"), Color("6b6257")]),
	"schoenen": PackedColorArray([Color("2a2420"), Color("3a2a1e")]),
	"haar": PackedColorArray([Color("2b2320"), Color("5a3a22"), Color("8a5a2b"), Color("c9a14a"), Color("b0b0aa"), Color("a3401f")]),
	"kraag": PackedColorArray([Color("ece6d8")]),
}

@export_group("Own shape")
## Each is the least and the most a doll's own build has of it; the blank has
## 1 (or 0 for a shift or a tilt). Sizes are factors, shifts metres on the
## model's head, the tilt degrees.
@export var head_size := Vector2(0.95, 1.12)
@export var head_width := Vector2(0.9, 1.12)
@export var head_height := Vector2(0.9, 1.22)
@export var nose_length := Vector2(0.6, 1.9)
@export var nose_width := Vector2(0.8, 1.4)
@export var eye_size := Vector2(0.85, 1.3)
## Further apart (+) or closer together.
@export var eye_spacing := Vector2(-0.008, 0.012)
@export var eye_height := Vector2(-0.008, 0.01)
## Worried (+, the inner ends up) or cross.
@export var brow_tilt := Vector2(-24.0, 26.0)
@export var brow_height := Vector2(-0.004, 0.02)
@export var ear_size := Vector2(0.8, 1.7)
@export var mouth_width := Vector2(0.7, 1.15)
@export var belly := Vector2(0.9, 1.38)
@export var arm_thickness := Vector2(0.82, 1.22)
@export var leg_thickness := Vector2(0.88, 1.18)
## The share of dolls that grow a moustache.
@export_range(0.0, 1.0, 0.01) var moustache_share := 0.45

@export_group("Hat")
## How far up the model's head a hat sits, in metres on the model's head.
@export_range(0.0, 0.5, 0.005) var hat_line := 0.285

var _traits: Dictionary = {}
## show_traits() was called since the doll stands in the scene.
var _told := false
var _parts: Dictionary = {}  # name -> Node3D
var _rest: Dictionary = {}  # name -> Transform3D, as the model has it
var _materials: Dictionary = {}  # paint -> Material
var _painted: Dictionary = {}  # paint -> the Color it shows now
## 0 until something was shown.
var _level := 0
var _face := 0
## What the face makes of this doll: see _roll().
var _own: Dictionary = {}
## How far the build is from the blank (0) to the doll's own (1), as shown.
var _blend := 0.0
var _grow: Dictionary = {}  # part -> 0..1 while it pops in
var _hat_scene: PackedScene
var _hat: Node3D
var _flow: Tween


func _ready() -> void:
	super()
	for node in find_children("*", "Node3D", true, false):
		_parts[String(node.name)] = node
		_rest[String(node.name)] = (node as Node3D).transform
	_make_paints()
	_show(false)


## What is known of the player whose doll this is: see the top of this file.
func show_traits(traits: Dictionary) -> void:
	_traits = traits.duplicate()
	if is_node_ready():
		# The first time it is told, the doll is that at once.
		_show(_told)
		_told = true


## What the doll shows now, for tests and tools: {level, face, hat (the hat's
## node or null), parts (the names of the parts in sight that appear or are
## kit), painted (the paints that are on), own (0..1, how far the build is its
## own)}.
func look() -> Dictionary:
	var parts: Array[String] = []
	for part_name: String in _listed():
		var part := _parts.get(part_name) as Node3D
		if part != null and part.visible:
			parts.append(part_name)
	var painted: Array[String] = []
	for paint: String in paints:
		if _level >= int(painted_at.get(paint, 1)):
			painted.append(paint)
	return {"level": _level, "face": _face, "hat": _hat, "parts": parts, "painted": painted, "own": _blend}


func _show(flowing: bool) -> void:
	var level := maxi(int(_traits.get("level", 1)), 1)
	var face := int(_traits.get("face", 0))
	var same_doll := _level > 0 and face == _face
	var gained := flowing and same_doll and level > _level and change_seconds > 0.0
	if not same_doll:
		_face = face
		_own = _roll(face)
	var before := _level
	_level = level

	if _flow != null:
		_flow.kill()
		_flow = null
		_grow.clear()

	for part_name: String in _listed():
		var part := _parts.get(part_name) as Node3D
		if part == null:
			continue
		var wanted := _wanted(part_name, level)
		if wanted and gained and not _wanted(part_name, before):
			_grow[part_name] = 0.0
			_flowing().tween_method(_pop.bind(part_name), 0.0, 1.0, change_seconds) \
					.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		part.visible = wanted

	for paint: String in _materials:
		var colour := _colour_of(paint) if level >= int(painted_at.get(paint, 1)) else wood
		var shown: Color = _painted.get(paint, wood)
		if gained and not colour.is_equal_approx(shown):
			_flowing().tween_method(_put_paint.bind(paint), shown, colour, change_seconds)
		else:
			_put_paint(colour, paint)

	var blend := clampf(inverse_lerp(1.0, float(own_shape_level), float(level)), 0.0, 1.0)
	if gained and not is_equal_approx(blend, _blend):
		_flowing().tween_method(_reshape, _blend, blend, change_seconds) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	else:
		_reshape(blend)

	_wear(_traits.get("hat") as PackedScene)


## The tween of a level gained, made when the first thing has to flow: a
## level that changes nothing makes none.
func _flowing() -> Tween:
	if _flow == null:
		_flow = create_tween().set_parallel()
	return _flow


## Every part that appears at some level, is kit, or is one of a choice.
func _listed() -> Array[String]:
	var listed: Array[String] = []
	listed.assign(appears_at.keys())
	for part_name: String in kit:
		if not listed.has(part_name):
			listed.append(part_name)
	for part_name in MOUTHS:
		if not listed.has(part_name):
			listed.append(part_name)
	listed.erase(MOUTH)
	return listed


func _wanted(part_name: String, level: int) -> bool:
	var key := part_name
	if MOUTHS.has(part_name):
		if part_name != str(_own.get("mouth", MOUTHS[0])):
			return false
		key = MOUTH
	elif part_name == MOUSTACHE and not bool(_own.get("moustache", false)):
		return false
	var at := int(kit.get(key, appears_at.get(key, 1)))
	return at > 0 and level >= at


## Everything a face decides, the same on every peer: the doll's own size of
## each part as {part: Vector3}, its shifts and tilts, its mouth, whether it
## has a moustache and which of each paint's colours it takes.
func _roll(face: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(face)
	var size := {}
	var shift := {}
	var tilt := {}
	var head := _between(rng, head_size)
	var width := _between(rng, head_width)
	size[HEAD] = Vector3(head * width, head * _between(rng, head_height), head * width)
	var nose := _between(rng, nose_width)
	# The nose lies on its back in the model: its length is its Y.
	size[NOSE] = Vector3(nose, _between(rng, nose_length), nose)
	var eye := _between(rng, eye_size)
	var apart := _between(rng, eye_spacing)
	var eye_up := _between(rng, eye_height)
	var brow := deg_to_rad(_between(rng, brow_tilt))
	var brow_up := _between(rng, brow_height)
	var ear := _between(rng, ear_size)
	for side in 2:
		# L is at +X, R at -X.
		var out := 1.0 if side == 0 else -1.0
		size[EYES[side]] = Vector3(eye, eye, 1.0)
		shift[EYES[side]] = Vector3(apart * out, eye_up, 0.0)
		shift[BROWS[side]] = Vector3(apart * out, eye_up + brow_up, 0.0)
		tilt[BROWS[side]] = -brow * out
		size[EARS[side]] = Vector3(1.0, ear, ear)
	var mouth := MOUTHS[rng.randi() % MOUTHS.size()]
	var wide := _between(rng, mouth_width)
	for mouth_name in MOUTHS:
		size[mouth_name] = Vector3(wide, 1.0, 1.0)
	var round := _between(rng, belly)
	for part_name in TORSO:
		size[part_name] = Vector3(lerpf(1.0, round, 0.4), 1.0, round)
	var arm := _between(rng, arm_thickness)
	for part_name in ARMS:
		size[part_name] = Vector3(arm, 1.0, arm)
	for part_name in HANDS:
		size[part_name] = Vector3.ONE * lerpf(1.0, arm, 0.5)
	var leg := _between(rng, leg_thickness)
	for part_name in LEGS:
		size[part_name] = Vector3(leg, 1.0, leg)
	var moustache := rng.randf() < moustache_share
	var picks := {}
	var names := colours.keys()
	names.sort()
	for paint: String in names:
		picks[paint] = rng.randi()
	return {"size": size, "shift": shift, "tilt": tilt, "mouth": mouth, "moustache": moustache, "picks": picks}


func _between(rng: RandomNumberGenerator, range_: Vector2) -> float:
	return rng.randf_range(range_.x, range_.y)


func _colour_of(paint: String) -> Color:
	var choices: PackedColorArray = colours.get(paint, PackedColorArray())
	if paint == COAT or choices.is_empty():
		return coat
	return choices[int((_own.get("picks", {}) as Dictionary).get(paint, 0)) % choices.size()]


## The build `blend` of the way from the blank to the doll's own.
func _reshape(blend: float) -> void:
	_blend = blend
	for part_name: String in _own.get("size", {}):
		_place(part_name)
	for part_name: String in _own.get("shift", {}):
		_place(part_name)
	_seat_hat()


func _place(part_name: String) -> void:
	var part := _parts.get(part_name) as Node3D
	if part == null:
		return
	var rest: Transform3D = _rest[part_name]
	var own_size: Vector3 = (_own.get("size", {}) as Dictionary).get(part_name, Vector3.ONE)
	var own_shift: Vector3 = (_own.get("shift", {}) as Dictionary).get(part_name, Vector3.ZERO)
	var own_tilt := float((_own.get("tilt", {}) as Dictionary).get(part_name, 0.0))
	var scale_ := Vector3.ONE.lerp(own_size, _blend) * maxf(float(_grow.get(part_name, 1.0)), 0.001)
	part.transform = Transform3D(
			rest.basis * Basis(Vector3.BACK, own_tilt * _blend) * Basis.from_scale(scale_),
			rest.origin + own_shift * _blend)


func _pop(grown: float, part_name: String) -> void:
	_grow[part_name] = grown
	_place(part_name)


# --- paint -------------------------------------------------------------------

## One material per paint, a copy of the model's own, on every part it covers.
func _make_paints() -> void:
	for paint: String in paints:
		var material: Material = null
		for part_name in paints[paint]:
			var part := _parts.get(part_name) as MeshInstance3D
			if part == null or part.mesh == null:
				continue
			if material == null:
				var source := part.mesh.surface_get_material(0)
				if source == null:
					break
				material = source.duplicate()
			part.material_override = material
		if material != null:
			_materials[paint] = material


func _put_paint(colour: Color, paint: String) -> void:
	_painted[paint] = colour
	var material: Material = _materials.get(paint)
	if material is ShaderMaterial:
		(material as ShaderMaterial).set_shader_parameter(&"albedo_color", colour)
	elif material is BaseMaterial3D:
		(material as BaseMaterial3D).albedo_color = colour


# --- the hat -----------------------------------------------------------------

func _wear(scene: PackedScene) -> void:
	if scene == _hat_scene:
		return
	_hat_scene = scene
	if _hat != null:
		_hat.get_parent().remove_child(_hat)
		_hat.queue_free()
		_hat = null
	var head := _parts.get(HEAD) as Node3D
	if scene == null or head == null:
		return
	_hat = scene.instantiate() as Node3D
	if _hat == null:
		return
	_hat.name = "Hoed"
	# Beside the head, not on it: a tall head should not stretch the hat.
	head.get_parent().add_child(_hat)
	_seat_hat()


func _seat_hat() -> void:
	var head := _parts.get(HEAD) as Node3D
	if _hat == null or head == null:
		return
	_hat.transform = Transform3D(
			Basis.from_scale(Vector3.ONE * head.transform.basis.get_scale().x),
			head.transform * Vector3(0.0, hat_line, 0.0))
