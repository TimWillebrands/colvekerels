extends StaticBody3D
## The root of a tower scene: what this kind of tower is, what it costs and how
## it stands, builds and turns. A scene per kind (pijltoren.tscn, ...) puts a
## behaviour script on its root that extends this one; open the scene to
## retune or restyle the kind.
##
## Nodes a tower scene has:
##   Vorm    CollisionShape3D: the simple shape kolvers and balls bump into
##   Basis   Node3D: the part that stands still (the model, or stand-ins)
##   and a moving part at its pivot (Kop or Wieken), used by the behaviour.
##   Rand*  sockets (bouwdoos/aansluiting.gd) of kind "rand" on the
##           faces of Vorm at deck height, so a deck lies flush against a side.
##           A built tower offers them, also while in the scaffold.
##   Honger  optional Node3D: shown only while the tower is empty, or asleep
##
## A tower eats: `stof` says what, `shots_per_ball` how far a ball of it goes.
## Without food it stops: its fire goes out and its head droops. A scene without
## a stof never hungers, and in a ruleset without the service "supply" none does.
##
## The torens module instantiates the scene for a built tower, for the ghost
## shown while placing, and once as a template to read the numbers from.
##
## These scripts hold the numbers and draw. What a tower does, and when, is in
## the core (slarp/torens/): the module tells it the numbers and calls
## draw() and the play functions below with what it answers.

const Layers = preload("res://core/layers.gd")
const Aansluiting = preload("res://bouwdoos/aansluiting.gd")
const Schim = preload("res://sfeer/schim.gd")

## What a tower does. The numbers are the core's: see toren.slarp.
enum Craft { NOTHING, SHOOTS, GUSTS, BURNS }

@export_group("Kind")
## What code and other players' games call this kind. Keep it short and stable.
@export var id := "toren"
## The name the player reads.
@export var label := "Toren"
## One or two plain sentences for the build menu.
@export_multiline var description := ""
## The group of the build menu this kind is listed under.
@export var category: StringName = &"torens"
## A picture for the HUD, 256 x 256. May be missing; the HUD shows text then.
@export_file("*.png") var icon := ""
## On: can be built from the first minute. Off: the team must unlock it
## (service "progress"; without that service every kind is unlocked).
@export var unlocked_from_start := false

@export_group("Cost and building")
## Duiten, before the builder's discount (bouw.korting).
@export var cost := 60
## Seconds the scaffold stands before the tower works, before bouw.tempo.
@export_range(0.1, 60.0, 0.1) var build_seconds := 4.0
## Radius of the ground it takes, in metres. Other towers, roads and walls
## keep this far away. Keep it close to the size of Vorm.
@export_range(0.3, 5.0, 0.05) var footprint_radius := 1.1
## How tall it stands, in metres: the space that must be free to build it.
@export_range(0.5, 12.0, 0.1) var height := 3.6

@export_group("Food")
## What it eats: a kind of ball. Empty: nothing, it always works.
@export_custom(PROPERTY_HINT_ENUM_SUGGESTION, "ijzer,turf,barnsteen") var stof := ""
## What one ball is worth, in shots (or gusts, or whatever it does).
@export_range(1, 500) var shots_per_ball := 40
## How many balls fit in it.
@export_range(1.0, 20.0, 0.5) var balls_max := 3.0
## How many balls are in it when it is built.
@export_range(0.0, 20.0, 0.25) var balls_at_start := 1.5
## Metres beyond its footprint in which it catches a ball of its stof.
@export_range(0.0, 10.0, 0.1) var catch_margin := 1.8
## Metres above its top in which it still catches one.
@export_range(0.0, 10.0, 0.1) var catch_above := 1.5
## Degrees the head hangs down when it is empty.
@export_range(0.0, 60.0, 1.0) var droop_deg := 22.0

@export_group("Part in the supply")
## What it is to the aanvoer module. "molen": strikes balls on. "schuur": the
## same, but takes in what nobody needs now. "gat": makes the nearest vein
## faster. Empty: only a mouth. "vlieger" is for the vlieger module: a ball of turf
## against it throws up its plane.
@export_custom(PROPERTY_HINT_ENUM_SUGGESTION, "molen,schuur,gat,vlieger") var role := ""
## Metres it strikes a ball, before molen.bereik. For a gat: how far from a
## vein it may stand.
@export_range(0.0, 150.0, 1.0) var relay_range := 34.0
## Seconds between two of its strokes, before molen.tempo.
@export_range(0.1, 30.0, 0.1) var relay_seconds := 1.6
## How many balls it holds.
@export_range(0, 200) var hold := 6
## For a gat: how much faster the vein gives (1: twice as fast).
@export_range(0.0, 5.0, 0.1) var vein_haste := 1.0
## Metres above the ground where a struck ball leaves.
@export_range(0.0, 20.0, 0.1) var relay_height := 2.0

@export_group("Reach")
## Metres from its middle, seen from above, in which it notices spirits.
@export_range(1.0, 60.0, 0.5) var attack_range := 11.0

@export_group("Kolvers in the way")
## Metres per second it gives a kolver right beside where its shot bursts, or, for
## one that blows, right beside itself; less further off (modules/stoot). 0: none.
@export_range(0.0, 30.0, 0.1) var shove := 0.0

var tower_id := -1
## The peer who built it: their bouw.toren_* bonuses apply.
var builder := 0
## The torens module.
var torens: Node
var is_ghost := false
## Shots left in it. The core keeps them.
var food: float:
	get:
		return torens.food_of(tower_id) if torens != null else 0.0
	set(shots):
		torens.set_food(tower_id, shots)

var _fires: Dictionary = {}  # Light3D -> true: the fires that go out
var _droop := 0.0
var _visual_rest: Dictionary = {}  # Node3D -> its resting position
var _scaffold: Node3D
var _built := false


## The module calls this before adding a built tower to the tree.
func setup(module: Node, id_in_set: int, data: Dictionary) -> void:
	torens = module
	tower_id = id_in_set
	builder = int(data.get("by", 0))
	_built = bool(data.get("ready", false))
	collision_layer = Layers.WORLD
	collision_mask = 0
	set_meta(&"tower_id", tower_id)


## Where its head turns and where shots leave, for the core.
func measures() -> Dictionary:
	var head := get_node_or_null(^"Kop") as Node3D
	var muzzle := get_node_or_null(^"Kop/Loop") as Node3D
	var pivot := head.position if head != null else Vector3.ZERO
	var mouth := muzzle.position if muzzle != null else Vector3.ZERO
	return {
		"head": head != null, "pivot_x": pivot.x, "pivot_y": pivot.y, "pivot_z": pivot.z,
		"muzzle": muzzle != null, "muzzle_x": mouth.x, "muzzle_y": mouth.y, "muzzle_z": mouth.z,
	}


func _ready() -> void:
	if is_ghost or torens == null:
		return
	for child in get_children():
		if child is Node3D and not (child is CollisionShape3D or child is Aansluiting):
			_visual_rest[child] = (child as Node3D).position
	if headless():
		return
	_find_fires(self)
	if not _built:
		var scene: PackedScene = torens.scaffold_scene
		if scene != null:
			_scaffold = scene.instantiate() as Node3D
			add_child(_scaffold)
			_scaffold.scale = Vector3(footprint_radius / 1.1, height / 3.6, footprint_radius / 1.1)
		_show_build(0.0)


## The sockets on this kind's sides, in tower space (see aansluiting.gd).
func sockets() -> Array[Dictionary]:
	return Aansluiting.of(self)


## Turns this instance into the see-through preview used while placing.
func make_ghost(material: Material) -> void:
	is_ghost = true
	collision_layer = 0
	collision_mask = 0
	process_mode = Node.PROCESS_MODE_DISABLED
	Aansluiting.strip(self)
	Schim.dress(self, material)


## Every physics tick, unless headless. `built` is 0 when the scaffold goes up
## and 1 when it works, `up` whether it is awake, `heading` the way its head
## looks and `wound` how far it is wound up for what comes (0 to 1; -1: nothing).
func draw(built: float, up: bool, heading: float, wound: float, delta: float) -> void:
	if not _built:
		_show_build(built)
		return
	_show_awake(up, delta)
	if up:
		_work(heading, wound, delta)


func _find_fires(node: Node) -> void:
	for child in node.get_children():
		if child is Light3D and (child as Light3D).visible:
			_fires[child] = true
		_find_fires(child)


## The fire goes out and the head sinks when it stops, and back.
func _show_awake(up: bool, delta: float) -> void:
	for fire: Light3D in _fires:
		if is_instance_valid(fire) and fire.visible != up:
			fire.visible = up
	var sign_of_hunger := get_node_or_null(^"Honger") as Node3D
	if sign_of_hunger != null:
		sign_of_hunger.visible = not up
	_droop = lerpf(_droop, 0.0 if up else deg_to_rad(droop_deg), 1.0 - exp(-4.0 * delta))
	var head := get_node_or_null(^"Kop") as Node3D
	if head != null:
		head.rotation.x = _droop


## The host says it is finished; on every peer.
func finish() -> void:
	_built = true
	_show_build(1.0)
	if _scaffold != null:
		_scaffold.queue_free()
		_scaffold = null
	if not headless():
		# A little settle, so finishing is seen.
		var tween := create_tween()
		for node: Node3D in _visual_rest:
			if is_instance_valid(node):
				tween.parallel().tween_property(node, "scale", Vector3(1.08, 0.92, 1.08), 0.08)
		tween.chain()
		for node: Node3D in _visual_rest:
			if is_instance_valid(node):
				tween.parallel().tween_property(node, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_on_finished()


## While building, the tower rises out of the ground inside its scaffold.
func _show_build(built: float) -> void:
	if headless():
		return
	var sunk := (1.0 - built) * height
	for node: Node3D in _visual_rest:
		if is_instance_valid(node) and node != _scaffold:
			var rest: Vector3 = _visual_rest[node]
			node.position = rest + Vector3.DOWN * sunk


func headless() -> bool:
	return torens == null or torens.ctx.headless


# --- overridden by behaviours ------------------------------------------------

## What it does: the core then reads the exports that belong to it.
func craft() -> Craft:
	return Craft.NOTHING


## Every physics tick that it is awake, unless headless.
func _work(_heading: float, _wound: float, _delta: float) -> void:
	pass


## The host decided that it acts, `delay` seconds from now.
func play_act(_delay: float) -> void:
	pass


## It acts: a shot leaves, a gust blows as far as `reach`, a fire flares.
func play_effect(_reach: float) -> void:
	pass


func _on_finished() -> void:
	pass


## Where a plane lies on it, in the world, its nose along +Z; null for none.
func berth() -> Variant:
	return null


## On every peer: whether its plane lies there.
func show_plane(_here: bool) -> void:
	pass


## On every peer: a ball it held was struck on to `to` (a mill), or came in.
## `held` is how many it holds now.
func show_relay(_to: Vector3, _held: int, _struck: bool) -> void:
	pass
