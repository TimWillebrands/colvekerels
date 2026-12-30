extends "res://core/module.gd"
## The tricks of the spirits: what makes each kind a problem of its own. The
## host decides; every peer sees it.
##
## Every child of this module is one trick (streek.gd), with its numbers in the
## inspector. A kind of spirit has the trick whose `id` its GeestSoort names in
## `trick`.
##
## The rules are in the core: slarp/streken/ (`_core`). Each tick this script
## tells it the numbers of the children, where the spirits with a trick and the
## kolvers are, and does what its events say. The core asks which spirits, balls
## or towers there are, and what a ray meets, when a trick wants to know. A new
## trick is a rule in the core, a file beside slarp/streken/sprong.slarp, and a
## child here with its numbers and what every peer hears and sees of it.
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

const Palet = preload("res://sfeer/palet.gd")
const Streek = preload("res://modules/streken/streek.gd")

## What the core tells, `tell!` in slarp/streken/streek.slarp: one of these, three
## whole numbers, a place and three more.
enum Event { RAY, WHICH, TELL, ACT, PACE, FACE, STRAY, WARD, CARRY, TAKE, DROP, SLEEP, SPAWN, THROW }
enum Which { SPIRITS, BALLS, TOWERS }
const EVENT_WIDTH := 10

## After a throw a kolver cannot be thrown again for this long, on top of
## the daze: one pack cannot keep a player down.
@export_range(0.0, 20.0, 0.1) var mercy_seconds := 2.5
## Colour of the rings and threads that announce a trick.
@export var warn_color := Palet.ZEEVONK

var _core := Kern.make(&"SlarpTricks")
var _tricks: Array[Streek] = []            # in the order of the core
var _of_kind: Dictionary[String, Streek] = {}   # null for a kind without a trick
var _kinds: Array[String] = []             # the core knows a kind by its index
var _kind_numbers: Dictionary[String, int] = {}
var _turn := 0
var _acts: Array[StringName] = [&""]       # and an act and a word too
var _words: Array[StringName] = [&""]


func _module_setup() -> void:
	for called in Kern.names(_core.act_names()):
		_acts.append(StringName(called))
	for called in Kern.names(_core.word_names()):
		_words.append(StringName(called))
	for child in get_children():
		if child is Streek:
			var trick: Streek = child
			trick.streken = self
			_tricks.append(trick)
	ctx.net.on_host_event(&"streken:tell", _on_tell)
	ctx.net.on_host_event(&"streken:throw", _on_throw)
	ctx.bus.on(&"mob.hit", _on_hit)
	ctx.bus.on(&"mob.died", _on_gone.bind(true))
	ctx.bus.on(&"mob.leaked", _on_gone.bind(false))
	ctx.bus.on(&"match.reset", _on_reset)


func _module_start() -> void:
	for index in _tricks.size():
		_tricks[index].tell_numbers(_core, index)


func _process(delta: float) -> void:
	if ctx == null or ctx.headless:
		return
	var by_trick := _spirits()
	for trick in _tricks:
		trick.draw(by_trick.get(trick, [] as Array[int]), delta)


# --- input for the core ------------------------------------------------------

## Lets a change in the inspector work while the game runs. One trick and one
## kind a tick.
func _tell_numbers() -> void:
	_core.set_rules(Kern.row(self, _core.rule_names()))
	_turn += 1
	if not _tricks.is_empty():
		_tricks[_turn % _tricks.size()].tell_numbers(_core, _turn % _tricks.size())
	if not _kinds.is_empty():
		_tell_kind(_turn % _kinds.size())


func _tell_kind(index: int) -> void:
	var service := mobs()
	var hp := float(service.info(_kinds[index]).get("hp", 1.0)) if service != null else 1.0
	_core.set_kind(index, _tricks.find(_trick_of(_kinds[index])), hp)


## The core's number for a kind of spirit.
func kind_number(kind: String) -> int:
	if not _kind_numbers.has(kind):
		_kind_numbers[kind] = _kinds.size()
		_kinds.append(kind)
		_tell_kind(_kind_numbers[kind])
	return _kind_numbers[kind]


## The core's number for an act, one of ACTS of modules/geesten/geesten.gd.
func act_number(act: StringName) -> int:
	if not _acts.has(act):
		_acts.append(act)
	return _acts.find(act)


## The spirits with a trick, in the numbers of `Seen` in the core.
func _spirit_rows(service: Object) -> PackedFloat64Array:
	var rows := PackedFloat64Array()
	for id: int in service.ids():
		var kind: String = service.kind_of(id)
		if _trick_of(kind) == null:
			continue
		var at: Variant = service.position_of(id)
		var home: Variant = service.road_position_of(id)
		if at == null or home == null:
			continue
		var stray: Vector3 = service.stray_of(id)
		rows.append_array([id, kind_number(kind), at.x, at.y, at.z, home.x, home.y, home.z, stray.x, stray.y, stray.z,
				service.hp_of(id), service.max_hp_of(id), service.lane_of(id), service.progress_of(id)])
	return rows


## Peer, x, y and z of every kolver's feet.
func _kolver_rows() -> PackedFloat64Array:
	var rows := PackedFloat64Array()
	var kolvers := ctx.service(&"kolvers")
	if kolvers == null:
		return rows
	for peer: int in kolvers.peer_ids():
		var feet: Variant = kolvers.position_of(peer)
		if feet is Vector3:
			rows.append_array([peer, feet.x, feet.y, feet.z])
	return rows


## The answer to a WHICH, in the numbers of `Thing` in the core: all, or only the
## one with this id.
func _things(which: Which, only: int) -> PackedFloat64Array:
	var rows := PackedFloat64Array()
	var service := _service_for(which)
	if service == null:
		return rows
	var ids: Array = service.ball_ids() if which == Which.BALLS else service.ids()
	if only >= 0:
		ids = [only]
	for id: int in ids:
		match which:
			Which.SPIRITS:
				var at: Variant = service.position_of(id)
				if at is Vector3:
					rows.append_array([id, kind_number(service.kind_of(id)), at.x, at.y, at.z, 0.0, 0.0, 0.0])
			Which.BALLS:
				var at: Variant = service.ball_position(id)
				var velocity: Variant = service.ball_velocity(id)
				if at is Vector3 and velocity is Vector3:
					rows.append_array([id, _stof_number(service.ball_kind(id)), at.x, at.y, at.z, velocity.length(), 0.0, 0.0])
			Which.TOWERS:
				var known: Dictionary = service.info(id)
				if not known.is_empty():
					var at: Vector3 = known["pos"]
					# `asleep` is a flag or the seconds left
					rows.append_array([id, 0.0, at.x, at.y, at.z, 0.0, float(known.get("ready", true)), float(known.get("asleep", false))])
	return rows


## Null when it cannot do what the tricks need of it.
func _service_for(which: Which) -> Object:
	match which:
		Which.BALLS:
			var balls := ctx.service(&"balls")
			return balls if balls != null and balls.has_method("ball_kind") else null
		Which.TOWERS:
			var towers := ctx.service(&"towers")
			return towers if towers != null and towers.has_method("sleep") else null
	return mobs()


## The index of what a spirit can carry, or 0.
func _stof_number(stof: String) -> int:
	return maxi(mobs().STOFFEN.find(stof), 0)


# --- host --------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if ctx == null or not ctx.net.is_host():
		return
	_tell_numbers()
	var service := mobs()
	_core.see_spirits(_spirit_rows(service) if service != null else PackedFloat64Array())
	_core.see_kolvers(_kolver_rows())
	_core.tick(delta)
	var events: PackedFloat64Array = _core.next()
	while not events.is_empty():
		_act(events)
		events = _core.next()


## Does what the core says, in order, and answers what it asks.
func _act(events: PackedFloat64Array) -> void:
	var service := mobs()
	for at in range(0, events.size(), EVENT_WIDTH):
		var a := int(events[at + 1])
		var b := int(events[at + 2])
		match int(events[at]) as Event:
			Event.PACE:
				service.pace(a, events[at + 7], events[at + 8])
			Event.FACE:
				service.face(a, _place(events, at) if b == 1 else null)
			Event.STRAY:
				service.stray(a, _place(events, at))
			Event.RAY:
				_core.met(ctx.physics.rays(events.slice(at + 4, at + EVENT_WIDTH)))
			Event.WHICH:
				_core.there(_things(a as Which, b))
			Event.WARD:
				service.ward(a, events[at + 7], events[at + 8])
			Event.TELL:
				_tell(a, _kinds[b], _words[int(events[at + 3])], _place(events, at), events[at + 7], events[at + 8])
			Event.ACT:
				service.act(a, _acts[b])
			Event.CARRY:
				service.carry(a, service.STOFFEN[b])
			Event.TAKE:
				ctx.service(&"balls").remove_ball(a)
			Event.DROP:
				var balls := ctx.service(&"balls")
				if balls != null:
					balls.spawn_ball(_place(events, at), Vector3.ZERO, service.STOFFEN[b])
			Event.SLEEP:
				ctx.service(&"towers").sleep(a, events[at + 7])
			Event.SPAWN:
				service.spawn(_kinds[a], b, events[at + 7], events[at + 8])
			Event.THROW:
				ctx.net.broadcast(&"streken:throw", [a, _place(events, at), events[at + 7], _kinds[b]])


func _place(events: PackedFloat64Array, at: int) -> Vector3:
	return Vector3(events[at + 4], events[at + 5], events[at + 6])


## `trick.hear(what, data)` on every peer, this one too, with the spirit's id,
## kind and place in the data.
func _tell(spirit: int, kind: String, what: StringName, place: Vector3, a: float, b: float) -> void:
	var trick := _trick_of(kind)
	var data := {"id": spirit, "kind": kind, "pos": mobs().position_of(spirit)}
	data.merge(trick.told(what, place, a, b), true)
	ctx.net.broadcast(&"streken:tell", [trick.id, what, data])


# --- for the tricks ----------------------------------------------------------

func mobs() -> Object:
	var found := ctx.service(&"mobs")
	return found if found != null and found.has_method("stray") else null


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
		_of_kind[kind] = _trick_called(StringName(service.info(kind).get("trick", &"")))
	return _of_kind[kind]


func _trick_called(id: StringName) -> Streek:
	for trick in _tricks:
		if trick.id == id:
			return trick
	return null


func _on_tell(_sender: int, payload: Variant) -> void:
	var trick := _trick_called(payload[0])
	if trick != null:
		trick.hear(payload[1], payload[2])


func _on_throw(_sender: int, payload: Variant) -> void:
	var peer: int = payload[0]
	var kolvers := ctx.service(&"kolvers")
	if peer == ctx.net.local_id() and kolvers != null:
		kolvers.launch_local(payload[1], true)
	ctx.bus.emit(&"kolver.dazed", {"peer": peer, "seconds": payload[2], "by": payload[3]})


func _on_hit(data: Dictionary) -> void:
	if not ctx.net.is_host() or mobs() == null or _trick_of(str(data.get("kind", ""))) == null:
		return
	var id := int(data["id"])
	_act(_core.hit(id, float(data["amount"]), mobs().hp_of(id), data["source"] == &"bal"))


func _on_gone(data: Dictionary, beaten: bool) -> void:
	if ctx.net.is_host() and _trick_of(str(data.get("kind", ""))) != null:
		_act(_core.gone(int(data["id"]), data["pos"], beaten))


func _on_reset(_data: Dictionary) -> void:
	_core.reset()
	for trick in _tricks:
		trick.forget_all()
