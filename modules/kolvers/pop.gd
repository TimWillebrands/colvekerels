extends "res://modules/kolvers/figuur.gd"
## A kolver's doll: a turned wooden figure that starts out as a blank and takes
## shape as its player spends points on the growth web. It is the root of
## figuren/pop.tscn, an inherited scene of modellen/kolver_pop.glb
## (art/kolver_pop-NN.crocotile), and of the scenes of the classes, which
## inherit pop.tscn and set `coat` and `kit`. It moves as figuur.gd says; run
## figuren/pop_proef.tscn to see what every branch makes of every class.
##
## kolver.gd hands it what is known of its player with show_traits():
##   taken  how many nodes the player has taken: how far the doll has taken
##          shape
##   shows  {name: amount}, summed over those nodes: what they dress it in. A
##          name is one of `trimmings` or of `accents`; the doll does not know
##          where it came from
##   face   a number; everything that makes this doll its own comes from it
##   hat    a PackedScene to wear on the head, or null
## None of them need be there. A doll nobody said anything about is a blank
## without a hat.
##
## Taking shape, by how many nodes are taken:
##   parts appear    `appears_at`
##   paint goes on   `painted_at`; until then a part is bare wood
##   the build goes from the blank everyone starts as to the doll's own, which
##                   it reaches at `own_shape_at`: head, nose, eyes, brows,
##                   ears, mouth, belly and limbs, each within its range under
##                   "Own shape"
## Dressing, by which nodes are taken:
##   trimmings       a set of parts, in sight once its amounts add up to 1
##   accents         limbs that grow thicker or leaner by their amount
## A node taken while the doll is on show pops the new parts in and lets paint
## and build flow for `change_seconds`. Everything else shows at once.
##
## The parts are the nodes of the model, by name. This script scales and
## shifts the parts (meshes), never the joints, so the clips stay as they are.
## More parts come from `more_parts`, a model that is a shelf of parts: each of
## its nodes hangs on the part `hangs_on` names, whose place is its origin, and
## moves and widens along with it. Where it lies on the shelf does not matter.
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
## How many nodes must be taken before a part appears, by the name of its
## node. 0 is never by itself: the tools, which a class has in its `kit`. A
## part that is listed neither here nor in `trimmings` is always there.
@export var appears_at: Dictionary[String, int] = {
	"Neus": 1, "OogL": 1, "OogR": 1,
	"Mond": 2, "WenkbrauwL": 2, "WenkbrauwR": 2,
	"OorL": 4, "OorR": 4, "Haar": 4,
	"Kraag": 6, "Knopen": 6,
	"Snor": 8,
	"Mokerkop": 0, "Blad": 0, "Kolfkop": 0, "Wichelkop": 0, "Lepel": 0,
}
## The parts this class has from the start: its tool.
@export var kit: PackedStringArray = []
## How many nodes must be taken before each paint goes on. Until then its
## parts are bare wood.
@export var painted_at: Dictionary[String, int] = {
	"huid": 1, "jas": 2, "broek": 3, "schoenen": 3, "haar": 4, "kraag": 6,
}
## With this many nodes taken the doll's build is wholly its own. With none it
## is the blank; in between it is on its way.
@export_range(1, 30) var own_shape_at := 9
## Seconds a new part takes to pop in, and paint and build take to flow, when
## a node is taken.
@export_range(0.0, 2.0, 0.05) var change_seconds := 0.6

@export_group("Dressing")
## What the nodes of the growth web can dress a doll in (`shows` of a
## Webknoop): a name -> the parts it puts in sight.
@export var trimmings: Dictionary[String, PackedStringArray] = {
	"schort": PackedStringArray(["Schort"]),
	"gordel": PackedStringArray(["Gordel"]),
	"planrol": PackedStringArray(["Planrol"]),
	"sjaal": PackedStringArray(["Sjaal", "SjaalVoor", "SjaalAchter"]),
	"epauletten": PackedStringArray(["EpauletL", "EpauletR"]),
	"ketel": PackedStringArray(["Ketel"]),
	"bandelier": PackedStringArray(["Bandelier"]),
	"schaatsen": PackedStringArray(["SchaatsL", "SchaatsR"]),
	"medaille": PackedStringArray(["Medaille"]),
	"vleugels": PackedStringArray(["VleugelL", "VleugelR"]),
	"waadlaarzen": PackedStringArray(["WaadlaarsL", "WaadlaarsR"]),
	"gildeketen": PackedStringArray(["Gildeketen"]),
	"buidel": PackedStringArray(["Buidel"]),
	"meetlat": PackedStringArray(["Meetlat"]),
	"kniestuk": PackedStringArray(["KniestukL", "KniestukR"]),
	"elleboog": PackedStringArray(["ElleboogstukL", "ElleboogstukR"]),
	"lint": PackedStringArray(["Lint"]),
	"lapje": PackedStringArray(["LapjeVoor", "LapjeAchter"]),
	"beenriem": PackedStringArray(["Beenriem"]),
	"kwast": PackedStringArray(["Kwast"]),
	"veer": PackedStringArray(["Veer"]),
	"kaphandschoen": PackedStringArray(["KaphandschoenL", "KaphandschoenR"]),
	"vuurpot": PackedStringArray(["Vuurpot"]),
	"amulet": PackedStringArray(["Amulet"]),
	"ijskraag": PackedStringArray(["IJskraag"]),
	"touwrol": PackedStringArray(["Touwrol"]),
	"kruiken": PackedStringArray(["KruikL", "KruikR"]),
	"posthoorn": PackedStringArray(["Posthoorn"]),
	"broodmand": PackedStringArray(["Broodmand"]),
	"kogelrek": PackedStringArray(["Kogelrek"]),
	"ketting": PackedStringArray(["Ketting"]),
	"gewei": PackedStringArray(["Gewei"]),
	"kandelaar": PackedStringArray(["Kandelaar"]),
	"zielenkooi": PackedStringArray(["Zielenkooi"]),
	"zevenmijlslaarzen": PackedStringArray(["ZevenmijlsL", "ZevenmijlsR"]),
	"zeiljas": PackedStringArray(["Zeiljas"]),
	"tonrug": PackedStringArray(["Tonrug"]),
	"kanonloop": PackedStringArray(["Kanonloop"]),
	"vangnet": PackedStringArray(["Vangnet"]),
	"mars": PackedStringArray(["Mars"]),
	"gereedschap": PackedStringArray(["Gereedschap"]),
	"kantelen": PackedStringArray(["KanteelL", "KanteelR"]),
	"weerhaan": PackedStringArray(["Weerhaan"]),
	"stormglas": PackedStringArray(["Stormglas"]),
}
@export_subgroup("More parts")
## A model whose nodes are parts the doll's own model lacks: tools, and what
## the web dresses it in (art/kolver_delen-NN.crocotile).
@export var more_parts: PackedScene
## What each of those parts hangs on: the name of the part (of the model, not
## a joint) whose place and turn is its origin.
@export var hangs_on: Dictionary[String, String] = {
	"Wichelkop": "Kolfkop", "Lepel": "Kolfkop",
	"KniestukL": "SchachtL", "KniestukR": "SchachtR",
	"ElleboogstukL": "OnderL", "ElleboogstukR": "OnderR",
	"Lint": "BovenL", "LapjeVoor": "Romp", "LapjeAchter": "Romp",
	"Beenriem": "BeenR", "Kwast": "Romp", "Veer": "Romp",
	"KaphandschoenL": "OnderL", "KaphandschoenR": "OnderR",
	"Vuurpot": "Romp", "Amulet": "Romp", "IJskraag": "Romp", "Touwrol": "Romp",
	"KruikL": "Romp", "KruikR": "Romp", "Posthoorn": "Romp", "Broodmand": "Romp",
	"Kogelrek": "Romp", "Ketting": "Romp", "Gewei": "Romp", "Kandelaar": "Romp",
	"Zielenkooi": "Romp", "ZevenmijlsL": "LaarsL", "ZevenmijlsR": "LaarsR",
	"Zeiljas": "Romp", "Tonrug": "Romp", "Kanonloop": "Romp", "Vangnet": "Romp",
	"Mars": "Romp", "Gereedschap": "Romp", "KanteelL": "Romp", "KanteelR": "Romp",
	"Weerhaan": "Romp", "Stormglas": "Romp",
}
@export_subgroup("")
## The limbs a node can lend an accent: a name -> the parts it makes thicker
## (0.1 is a tenth) or leaner (-0.1).
@export var accents: Dictionary[String, PackedStringArray] = {
	"armen": PackedStringArray(["BovenL", "BovenR", "OnderL", "OnderR"]),
	"handen": PackedStringArray(["HandL", "HandR"]),
	"benen": PackedStringArray(["BeenL", "BeenR", "SchachtL", "SchachtR"]),
	"romp": PackedStringArray(["Romp", "Riem"]),
}
## The leanest and the thickest an accent makes a limb, however many nodes
## add to it.
@export var accent_range := Vector2(0.7, 1.45)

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

@export_group("Without a player")
## What a doll that stands somewhere as scenery shows, in the words of
## show_traits(): {"taken": 12, "face": 3, "shows": {"sjaal": 1.0}, "hat": a scene}.
@export var starts_as: Dictionary = {}

var _traits: Dictionary = {}
## show_traits() was called since the doll stands in the scene.
var _told := false
var _parts: Dictionary = {}  # name -> Node3D
var _rest: Dictionary = {}  # name -> Transform3D, as the model has it
var _materials: Dictionary = {}  # paint -> Material
var _painted: Dictionary = {}  # paint -> the Color it shows now
## -1 until something was shown.
var _taken := -1
var _face := 0
## What the face makes of this doll: see _roll().
var _own: Dictionary = {}
## How far the build is from the blank (0) to the doll's own (1), as shown.
var _blend := 0.0
## How thick the accents make each part, as shown: part -> factor.
var _accent: Dictionary = {}
var _grow: Dictionary = {}  # part -> 0..1 while it pops in
var _hat_scene: PackedScene
var _hat: Node3D
var _flow: Tween


func _ready() -> void:
	super()
	_hang_more_parts()
	for node in find_children("*", "Node3D", true, false):
		_parts[String(node.name)] = node
		_rest[String(node.name)] = (node as Node3D).transform
	_make_paints()
	if _traits.is_empty():
		_traits = starts_as.duplicate()
	_show(false)


## Takes the parts off the shelf and hangs each on the part it goes with.
func _hang_more_parts() -> void:
	if more_parts == null:
		return
	var shelf := more_parts.instantiate()
	var listed := _listed()
	for part_name: String in hangs_on:
		var part := shelf.find_child(part_name, true, false) as Node3D
		var place := find_child(hangs_on[part_name], true, false) as Node3D
		if part == null or place == null:
			push_warning("[pop] no part %s, or nothing called %s to hang it on" % [part_name, hangs_on[part_name]])
			continue
		part.get_parent().remove_child(part)
		part.owner = null
		if listed.has(String(place.name)):
			# That part can be out of sight, and would take this one with it.
			place.get_parent().add_child(part)
			part.transform = place.transform.orthonormalized()
		else:
			# Metres on the shelf are metres on the doll, however the place is scaled.
			place.add_child(part)
			part.transform = Transform3D(Basis.from_scale(Vector3.ONE / place.basis.get_scale()), Vector3.ZERO)
		part.visible = false
	shelf.free()


## What is known of the player whose doll this is: see the top of this file.
func show_traits(traits: Dictionary) -> void:
	_traits = traits.duplicate()
	if is_node_ready():
		# The first time it is told, the doll is that at once.
		_show(_told)
		_told = true


## What the doll shows now, for tests and tools: {taken, face, hat (the hat's
## node or null), parts (the names of the parts in sight that need not be),
## painted (the paints that are on), own (0..1, how far the build is its own),
## accent (part -> factor, how thick the accents make it)}.
func look() -> Dictionary:
	var parts: Array[String] = []
	for part_name: String in _listed():
		var part := _parts.get(part_name) as Node3D
		if part != null and part.visible:
			parts.append(part_name)
	var painted: Array[String] = []
	for paint: String in paints:
		if _taken >= int(painted_at.get(paint, 0)):
			painted.append(paint)
	return {"taken": _taken, "face": _face, "hat": _hat, "parts": parts, "painted": painted, "own": _blend, "accent": _accent.duplicate()}


func _show(flowing: bool) -> void:
	var taken := maxi(int(_traits.get("taken", 0)), 0)
	var shows: Dictionary = _traits.get("shows", {})
	var face := int(_traits.get("face", 0))
	var same_doll := _taken >= 0 and face == _face
	var gained := flowing and same_doll and taken > _taken and change_seconds > 0.0
	if not same_doll:
		_face = face
		_own = _roll(face)
	_taken = taken

	if _flow != null:
		_flow.kill()
		_flow = null
		_grow.clear()

	for part_name: String in _listed():
		var part := _parts.get(part_name) as Node3D
		if part == null:
			continue
		var wanted := _wanted(part_name, taken, shows)
		if wanted and gained and not part.visible:
			_grow[part_name] = 0.0
			_flowing().tween_method(_pop.bind(part_name), 0.0, 1.0, change_seconds) \
					.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		else:
			_place(part_name)
		part.visible = wanted

	for paint: String in _materials:
		var colour := _colour_of(paint) if taken >= int(painted_at.get(paint, 0)) else wood
		var shown: Color = _painted.get(paint, wood)
		if gained and not colour.is_equal_approx(shown):
			_flowing().tween_method(_put_paint.bind(paint), shown, colour, change_seconds)
		else:
			_put_paint(colour, paint)

	var blend := clampf(float(taken) / float(own_shape_at), 0.0, 1.0)
	var accent := _accent_of(shows)
	if gained and not (is_equal_approx(blend, _blend) and accent == _accent):
		_flowing().tween_method(_reshape.bind(_blend, blend, _accent, accent), 0.0, 1.0, change_seconds) \
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	else:
		_reshape(1.0, blend, blend, accent, accent)

	_wear(_traits.get("hat") as PackedScene)


## The tween of a node taken, made when the first thing has to flow: a node
## that changes nothing makes none.
func _flowing() -> Tween:
	if _flow == null:
		_flow = create_tween().set_parallel()
	return _flow


## Every part that need not be in sight.
func _listed() -> Array[String]:
	var listed: Array[String] = []
	listed.assign(appears_at.keys())
	listed.append_array(MOUTHS)
	listed.erase(MOUTH)
	for dress: String in trimmings:
		listed.append_array(trimmings[dress])
	return listed


func _wanted(part_name: String, taken: int, shows: Dictionary) -> bool:
	if kit.has(part_name):
		return true
	for dress: String in trimmings:
		if trimmings[dress].has(part_name):
			return float(shows.get(dress, 0.0)) > 0.999
	var key := part_name
	if MOUTHS.has(part_name):
		if part_name != str(_own.get("mouth", MOUTHS[0])):
			return false
		key = MOUTH
	elif part_name == MOUSTACHE and not bool(_own.get("moustache", false)):
		return false
	var at := int(appears_at.get(key, 0))
	return at > 0 and taken >= at


## How thick `shows` makes each part that can have an accent: part -> factor.
func _accent_of(shows: Dictionary) -> Dictionary:
	var accent := {}
	for limb: String in accents:
		var thick := clampf(1.0 + float(shows.get(limb, 0.0)), accent_range.x, accent_range.y)
		for part_name in accents[limb]:
			accent[part_name] = thick
	return accent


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


## The build and the accents, `share` of the way from one to the other. A
## build of 0 is the blank's, 1 the doll's own.
func _reshape(share: float, from: float, to: float, accent_from: Dictionary, accent_to: Dictionary) -> void:
	_blend = lerpf(from, to, share)
	var accent := {}
	for part_name: String in accent_to:
		accent[part_name] = lerpf(float(accent_from.get(part_name, 1.0)), float(accent_to[part_name]), share)
	_accent = accent
	for part_name: String in _own.get("size", {}):
		_place(part_name)
	for part_name: String in _own.get("shift", {}):
		_place(part_name)
	for part_name: String in _accent:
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
	# Thicker is across the limb: a hand grows all round.
	var thick := float(_accent.get(part_name, 1.0))
	scale_ *= Vector3(thick, thick if HANDS.has(part_name) else 1.0, thick)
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
