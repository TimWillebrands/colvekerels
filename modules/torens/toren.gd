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
##   Rand*  sockets (modules/bouwsels/aansluiting.gd) of kind "rand" on the
##           faces of Vorm at deck height, so a deck lies flush against a side.
##           A built tower offers them, also while in the scaffold.
##   Honger  optional Node3D: shown only while the tower is empty, or asleep
##
## A tower eats: `stof` says what, `shots_per_ball` how far a ball of it goes.
## Without food it stops: its fire goes out and its head droops. The torens
## module counts (feed(), spend()); a scene without a stof never hungers, and
## in a ruleset without the service "supply" none does.
##
## The torens module instantiates the scene for a built tower, for the ghost
## shown while placing, and once as a template to read the numbers from.
## Bonuses from "mods" are applied by the module (see stat()), never here.

const Layers = preload("res://core/layers.gd")
const Aansluiting = preload("res://modules/bouwsels/aansluiting.gd")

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
## faster. Empty: only a mouth.
@export_custom(PROPERTY_HINT_ENUM_SUGGESTION, "molen,schuur,gat") var role := ""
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

var tower_id := -1
## The peer who built it: their bouw.toren_* bonuses apply.
var builder := 0
var is_ready := false
var build_total := 0.0
var build_left := 0.0
## Host: what this tower has done, for info().
var kills := 0
var damage_done := 0.0
## The torens module, which knows about mods, mobs and the network.
var torens: Node
var is_ghost := false
## Shots left in it. Not used when it eats nothing.
var food := 0.0
## Seconds it still sleeps: a mare rode it.
var asleep_left := 0.0
## Seconds it still burns brighter after a far ball.
var glow_left := 0.0

var _fires: Dictionary = {}  # Light3D -> true: the fires that go out
var _droop := 0.0
var _visual_rest: Dictionary = {}  # Node3D -> its resting position
var _scaffold: Node3D


## The module calls this before adding a built tower to the tree.
func setup(module: Node, id_in_set: int, data: Dictionary) -> void:
	torens = module
	tower_id = id_in_set
	builder = int(data.get("by", 0))
	build_total = maxf(float(data.get("total", build_seconds)), 0.01)
	build_left = clampf(float(data.get("left", build_total)), 0.0, build_total)
	is_ready = bool(data.get("ready", false))
	kills = int(data.get("kills", 0))
	damage_done = float(data.get("damage", 0.0))
	food = float(data.get("load", shots_per_ball * balls_at_start * float(torens.food_at_start)))
	asleep_left = float(data.get("sleep", 0.0))
	collision_layer = Layers.WORLD
	collision_mask = 0
	set_meta(&"tower_id", tower_id)


func _ready() -> void:
	if is_ghost or torens == null:
		return
	for child in get_children():
		if child is Node3D and not (child is CollisionShape3D or child is Aansluiting):
			_visual_rest[child] = (child as Node3D).position
	if not torens.ctx.headless:
		_find_fires(self)
	if not is_ready and not torens.ctx.headless:
		var scene: PackedScene = torens.scaffold_scene
		if scene != null:
			_scaffold = scene.instantiate() as Node3D
			add_child(_scaffold)
			_scaffold.scale = Vector3(footprint_radius / 1.1, height / 3.6, footprint_radius / 1.1)
	_show_build()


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
	for child in get_children():
		if child is CollisionShape3D:
			(child as CollisionShape3D).disabled = true
	_tint(self, material)


func _tint(node: Node, material: Material) -> void:
	if node is Light3D:
		# A tower that is not built yet has no fire.
		(node as Light3D).visible = false
	if node is GeometryInstance3D:
		var geometry := node as GeometryInstance3D
		geometry.material_override = material
		geometry.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children():
		_tint(child, material)


func _physics_process(delta: float) -> void:
	if is_ghost or torens == null:
		return
	if not is_ready:
		build_left = maxf(build_left - delta, 0.0)
		_show_build()
		if build_left <= 0.0 and torens.ctx.net.is_host():
			torens.host_tower_built(self)
		return
	asleep_left = maxf(asleep_left - delta, 0.0)
	glow_left = maxf(glow_left - delta, 0.0)
	var up := awake()
	_show_awake(up, delta)
	if up:
		_work(delta)
	else:
		_rest(delta)


## Does it work now? Not while it sleeps, nor when it is empty.
func awake() -> bool:
	return asleep_left <= 0.0 and (not is_empty() or need_share() > 0.0)


## It should have eaten, and has nothing left.
func is_empty() -> bool:
	return eats() and food < 1.0


## Does it need food here? Only when somebody can bring it.
func eats() -> bool:
	return stof != "" and torens != null and torens.has_supply()


## The most it can hold, in shots.
func load_max() -> float:
	return shots_per_ball * balls_max * maxf(1.0 + torens.team_bonus(&"toren.lading"), 0.1) if torens != null else 0.0


## The share of its speed at which it works on when empty (toren.nood).
func need_share() -> float:
	return clampf(torens.owner_bonus(builder, &"toren.nood"), 0.0, 1.0) if torens != null else 0.0


## How fast it works for what it ate: 1, more while it glows, less when empty.
func pace() -> float:
	var out := 1.0
	if is_empty():
		out = need_share()
	if glow_left > 0.0:
		out *= 1.0 + torens.glow_haste
	return out


func _find_fires(node: Node) -> void:
	for child in node.get_children():
		if child is Light3D and (child as Light3D).visible:
			_fires[child] = true
		_find_fires(child)


## The fire goes out and the head sinks when it stops, and back.
func _show_awake(up: bool, delta: float) -> void:
	if headless():
		return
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
	if is_ready:
		return
	is_ready = true
	build_left = 0.0
	_show_build()
	if _scaffold != null:
		_scaffold.queue_free()
		_scaffold = null
	if not torens.ctx.headless:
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


## 0 when the scaffold goes up, 1 when it works.
func build_progress() -> float:
	if is_ready:
		return 1.0
	return clampf(1.0 - build_left / build_total, 0.0, 0.99)


## While building, the tower rises out of the ground inside its scaffold.
func _show_build() -> void:
	if torens == null or torens.ctx.headless:
		return
	var sunk := (1.0 - build_progress()) * height
	if is_ready:
		sunk = 0.0
	for node: Node3D in _visual_rest:
		if is_instance_valid(node) and node != _scaffold:
			var rest: Vector3 = _visual_rest[node]
			node.position = rest + Vector3.DOWN * sunk


# --- for behaviours ----------------------------------------------------------

## A number with this tower's bonuses: "schade", "bereik", "tempo" or "kracht".
func stat(key: String, base: float) -> float:
	if torens == null:
		return base
	return torens.boosted(self, key, base)


func reach() -> float:
	return stat("bereik", attack_range)


## The middle of the footprint on the ground, in the world.
func ground_point() -> Vector3:
	return global_position


func mobs() -> Object:
	return torens.mobs_service() if torens != null else null


func is_host() -> bool:
	return torens != null and torens.ctx.net.is_host()


func headless() -> bool:
	return torens == null or torens.ctx.headless


## Turns `pivot` around its Y axis toward a point, at most `speed` rad/s.
## The pivot's front is +Z, like the models. Returns how far off it still is.
func turn_toward(pivot: Node3D, target: Vector3, speed: float, delta: float) -> float:
	var parent_space := (pivot.get_parent() as Node3D).global_transform
	var local := parent_space.affine_inverse() * target - pivot.position
	if Vector2(local.x, local.z).length_squared() < 0.0001:
		return 0.0
	var wanted := atan2(local.x, local.z)
	var off := wrapf(wanted - pivot.rotation.y, -PI, PI)
	var step := clampf(off, -speed * delta, speed * delta)
	pivot.rotation.y += step
	return absf(off - step)


# --- overridden by behaviours ------------------------------------------------

## Every physics tick once built, on every peer. Aim and animate everywhere;
## decide to act only on the host (torens.host_act).
func _work(_delta: float) -> void:
	pass


## On every peer: the host decided to act on `target` (a spirit id, or -1),
## seen last at `target_pos`; the effect lands after `delay` seconds.
func play_act(_target: int, _target_pos: Vector3, _delay: float) -> void:
	pass


func _on_finished() -> void:
	pass


## Every physics tick while it sleeps or is empty, on every peer.
func _rest(_delta: float) -> void:
	pass


## On every peer: a ball it held was struck on to `to` (a mill), or came in.
## `held` is how many it holds now.
func show_relay(_to: Vector3, _held: int, _struck: bool) -> void:
	pass
