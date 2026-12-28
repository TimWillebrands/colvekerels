extends "res://core/module.gd"
## The tricks of the spirits: what makes each kind a problem of its own. The
## host decides; every peer sees it.
##
## Every child of this module is one trick (streek.gd), with its numbers in the
## inspector. A kind of spirit has the trick whose `id` its GeestSoort names in
## `trick`. A new trick is a script that extends streek.gd and a child here.
##
##   sprong    weerwolf    crouches, howls, leaps at a kolver near its road
##   buit      aardman     runs to a ball of stof that lies near, carries it off
##   sluier    witwief     veils spirits near her against towers
##   staar     mare        stares a tower to sleep, one at a time
##   stamp     bullebak    a stamp that throws who stands near on the ground
##   schipper  schipper    swings his anchor, calls his crew, in phases
##
## Uses services "mobs" (its trick calls), "kolvers", "balls" (buit; needs
## ball_kind) and "towers" (staar; needs sleep). What is missing turns that
## trick off.
## Bus: emits on every peer
##   "kolver.dazed" {peer, seconds, by}   by: the id of the spirit's kind. The
##                                        kolver is thrown too, by its own peer
##   "mob.howl" {id, kind, pos, to, seconds, peer}   it will leap at `to`
##   "mob.leapt" {id, kind, pos, to, seconds}, "mob.landed" {id, kind, pos, hit}
##   "mob.stole", "mob.dropped", "mob.carried_off" {id, kind, pos, stof}
##   "mob.gaze" {id, kind, pos, tower, to, seconds}, "mob.gaze_end" {id, kind, pos, done}
##   "mob.raised" {id, kind, pos, radius, seconds}, "mob.stamped" {id, kind, pos, radius}
##   "mob.phase" {id, kind, pos, phase, of}, "mob.called" {id, kind, pos, count}
##   and "mob.foiled" {id, kind, pos}     a hit in time broke off a leap or a gaze
## Reacts to "mob.hit", "mob.died", "mob.leaked" and "match.reset".
## Net: event "streken:tell" (one trick to its own self on every peer) and
## "streken:throw". What a spirit does (its act, where it is, what it carries)
## travels with its state, so who joins late sees that too.

const Layers = preload("res://core/layers.gd")
const Palet = preload("res://sfeer/palet.gd")
const Streek = preload("res://modules/streken/streek.gd")

## After a throw a kolver cannot be thrown again for this long, on top of
## the daze: one pack cannot keep a player down.
@export_range(0.0, 20.0, 0.1) var mercy_seconds := 2.5
## Colour of the rings and threads that announce a trick.
@export var warn_color := Palet.ZEEVONK

var _tricks: Dictionary = {}    # trick id -> Streek
var _of_kind: Dictionary = {}   # kind -> Streek or null
var _spared: Dictionary = {}    # host: peer -> seconds on _clock until it can be thrown again
var _clock := 0.0


func _module_setup() -> void:
	for child in get_children():
		if child is Streek:
			var trick: Streek = child
			trick.streken = self
			_tricks[trick.id] = trick
	ctx.net.on_host_event(&"streken:tell", _on_tell)
	ctx.net.on_host_event(&"streken:throw", _on_throw)
	ctx.bus.on(&"mob.hit", _on_hit)
	ctx.bus.on(&"mob.died", _on_gone.bind(true))
	ctx.bus.on(&"mob.leaked", _on_gone.bind(false))
	ctx.bus.on(&"match.reset", _on_reset)


func _physics_process(delta: float) -> void:
	if ctx == null or not ctx.net.is_host():
		return
	_clock += delta
	var by_trick := _spirits()
	for trick: Streek in _tricks.values():
		trick.host_tick(by_trick.get(trick, [] as Array[int]), delta)


func _process(delta: float) -> void:
	if ctx == null or ctx.headless:
		return
	var by_trick := _spirits()
	for trick: Streek in _tricks.values():
		trick.draw(by_trick.get(trick, [] as Array[int]), delta)


# --- for the tricks ----------------------------------------------------------

func mobs() -> Object:
	var found := ctx.service(&"mobs")
	return found if found != null and found.has_method("stray") else null


## Peers whose kolver's feet are within `reach` of a point seen from above and
## at most `rise` higher or lower: [{peer, pos, far}], nearest first.
func kolvers_near(at: Vector3, reach: float, rise: float) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var kolvers := ctx.service(&"kolvers")
	if kolvers == null:
		return found
	for peer: int in kolvers.peer_ids():
		var pos: Variant = kolvers.position_of(peer)
		if not (pos is Vector3) or absf((pos as Vector3).y - at.y) > rise:
			continue
		var far := Vector2(pos.x - at.x, pos.z - at.z).length()
		if far <= reach:
			found.append({"peer": peer, "pos": pos, "far": far})
	found.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["far"] < b["far"])
	return found


## Host: this kolver was thrown a moment ago and is left alone.
func spared(peer: int) -> bool:
	return float(_spared.get(peer, -1.0)) > _clock


## Host: throws a kolver and leaves them dazed. False when they are spared.
func throw_kolver(peer: int, velocity: Vector3, seconds: float, by: String) -> bool:
	if spared(peer):
		return false
	_spared[peer] = _clock + seconds + mercy_seconds
	ctx.net.broadcast(&"streken:throw", [peer, velocity, seconds, by])
	return true


## Host: `trick.hear(what, data)` on every peer, this one too.
func tell(trick: Streek, what: StringName, data: Dictionary) -> void:
	ctx.net.broadcast(&"streken:tell", [trick.id, what, data])


## The ground under a point, looked for from `up` above it to `down` below;
## the point itself when there is none.
func ground_at(point: Vector3, up: float = 2.0, down: float = 6.0) -> Vector3:
	var hit := _ray(point + Vector3.UP * up, point + Vector3.DOWN * down)
	return hit["position"] if not hit.is_empty() else point


## True when nothing solid stands between two points.
func clear_between(from: Vector3, to: Vector3) -> bool:
	return _ray(from, to).is_empty()


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, Layers.WORLD))


## A ring on the ground that closes in on `radius` in `seconds` and flares as
## it gets there: here, and then.
func ring(at: Vector3, radius: float, seconds: float) -> void:
	if ctx.headless:
		return
	var material := glow_material(0.0)
	var made := _ring_mesh(radius, material)
	made.position = at + Vector3.UP * 0.08
	add_child(made)
	var tween := made.create_tween()
	made.scale = Vector3.ONE * 1.7
	tween.tween_property(made, "scale", Vector3.ONE, seconds).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.parallel().tween_property(material, "albedo_color:a", 0.85, seconds)
	tween.tween_property(material, "albedo_color:a", 0.0, 0.25)
	tween.tween_callback(made.queue_free)


## A ring that runs out over the ground to `radius`.
func wave(at: Vector3, radius: float) -> void:
	if ctx.headless:
		return
	var material := glow_material(0.9)
	var made := _ring_mesh(radius, material)
	made.position = at + Vector3.UP * 0.12
	made.scale = Vector3.ONE * 0.1
	add_child(made)
	var tween := made.create_tween()
	tween.tween_property(made, "scale", Vector3(1.0, 3.0, 1.0), 0.3).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.parallel().tween_property(material, "albedo_color:a", 0.0, 0.45)
	tween.tween_callback(made.queue_free)


func glow_material(alpha: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = Color(warn_color, alpha)
	return material


func _ring_mesh(radius: float, material: Material) -> MeshInstance3D:
	var mesh := TorusMesh.new()
	mesh.outer_radius = radius
	mesh.inner_radius = maxf(radius - 0.14, 0.05)
	mesh.rings = 40
	mesh.ring_segments = 4
	mesh.material = material
	var made := MeshInstance3D.new()
	made.mesh = mesh
	made.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	made.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	return made


# --- inside --------------------------------------------------------------------

## The living spirits by their trick: Streek -> Array[int].
func _spirits() -> Dictionary:
	var found := {}
	var service := mobs()
	if service == null:
		return found
	for id: int in service.ids():
		var trick := _trick_of(service.kind_of(id))
		if trick != null:
			if not found.has(trick):
				found[trick] = [] as Array[int]
			found[trick].append(id)
	return found


func _trick_of(kind: String) -> Streek:
	if not _of_kind.has(kind):
		var service := mobs()
		if service == null:
			return null
		_of_kind[kind] = _tricks.get(StringName(service.info(kind).get("trick", &"")))
	return _of_kind[kind]


func _on_tell(_sender: int, payload: Variant) -> void:
	var trick: Streek = _tricks.get(payload[0])
	if trick != null:
		trick.hear(payload[1], payload[2])


func _on_throw(_sender: int, payload: Variant) -> void:
	var peer: int = payload[0]
	var kolvers := ctx.service(&"kolvers")
	if peer == ctx.net.local_id() and kolvers != null:
		kolvers.launch_local(payload[1], true)
	ctx.bus.emit(&"kolver.dazed", {"peer": peer, "seconds": payload[2], "by": payload[3]})


func _on_hit(data: Dictionary) -> void:
	var trick := _trick_of(str(data.get("kind", "")))
	if trick != null and ctx.net.is_host():
		trick.host_hit(int(data["id"]), float(data["amount"]), data["source"])


func _on_gone(data: Dictionary, beaten: bool) -> void:
	var trick := _trick_of(str(data.get("kind", "")))
	if trick != null and ctx.net.is_host():
		trick.host_gone(int(data["id"]), data["pos"], beaten)


func _on_reset(_data: Dictionary) -> void:
	_spared.clear()
	for trick: Streek in _tricks.values():
		trick.forget_all()
