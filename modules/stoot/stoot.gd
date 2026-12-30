extends "res://core/module.gd"
## Friendly fire. What flies against a kolver pushes them: the ball of a friend, the
## dart or the stone of a tower, the impact of a stroke, a gust of the windmill.
## Nobody is hurt by it. It costs you your footing, and sometimes the edge you stood
## on; it can also bring you somewhere.
##
## A ball gives and takes as two bodies do that bump (slarp/stoot/): by their masses,
## along the line between them. The ball loses what the kolver gets and goes off
## another way. What comes low lifts, what grazes turns you aside, and who ran along
## with it hardly feels it. A ball slower than `least_speed` does nothing, so you can
## walk up to one, and your own does nothing for `own_seconds` after the stroke, or
## one behind you would knock you over. Off a wall it knows no friends.
##
## A shot of a tower goes on after it, for it is on its way to a spirit. What bursts or
## blows pushes away from its middle, less further off.
##
## Who decides: the host, for the balls, for it moves them. The peer of a kolver, for
## what every peer sees by itself: shots, bursts and gusts, as with "world.blast".
##
## Uses services "kolvers" (launch_local, position_of, velocity_of, size_of), "balls"
## (ball_position, ball_velocity, ball_mass, deflect_ball) and "towers" (shots). Without
## one, that kind of push is off.
## Bus: emits "kolver.pushed" {peer, by, source, speed, pos, push}: on every peer for a
## ball (source "bal", by who struck it), and on that of the kolver only for a shot
## ("toren.pijltoren"), a burst ("inslag") or a gust. `push` is what it added to their
## velocity, `speed` how much that is, `pos` where it hit. Reacts to "stroke.struck",
## "mob.impact" and "tower.shoved".
## Net: "stoot:raak" (to all).

const Loper = preload("res://core/loper.gd")

@export_group("Bump")
## What a kolver weighs, in kilos, with all he carries. A ball of iron weighs 6.
@export_range(1.0, 500.0, 1.0) var kolver_mass := 62.0
## 0: ball and kolver go on together; 1: they lose nothing and part as fast as they met.
@export_range(0.0, 1.0, 0.05) var bounce := 0.35
## The share of a push that is added upward. Without any the ground stops who stands
## on it at once.
@export_range(0.0, 1.0, 0.01) var lift := 0.35
## What comes at somebody slower than this, in m/s, does nothing.
@export_range(0.0, 40.0, 0.5) var least_speed := 7.0
## No push gives more speed than this, in m/s.
@export_range(1.0, 40.0, 0.5) var most_speed := 16.0
## Seconds after a stroke in which that ball goes past who struck it.
@export_range(0.0, 3.0, 0.05) var own_seconds := 0.45
## Seconds before the same thing can push the same kolver again.
@export_range(0.0, 3.0, 0.05) var again_seconds := 0.3

@export_group("Footing")
## Seconds without footing for each m/s of a push, and the most of it.
@export_range(0.0, 1.0, 0.01) var reel_per_speed := 0.12
@export_range(0.0, 5.0, 0.05) var reel_most := 1.1

@export_group("Impact of a stroke")
## The speed in m/s it gives to a kolver in its middle, when the ball came with
## `burst_smak` (mass times speed) and the impact is `burst_radius` metres wide.
@export_range(0.0, 40.0, 0.5) var burst_speed := 8.0
@export_range(1.0, 1000.0, 1.0) var burst_smak := 100.0
@export_range(0.5, 20.0, 0.1) var burst_radius := 3.5

var _balls := Kern.make(&"SlarpBumps")  # the host's: every ball against everybody
var _shots := Kern.make(&"SlarpBumps")  # every peer's: the shots of towers against its own kolver


func _module_setup() -> void:
	ctx.net.on_host_event(&"stoot:raak", _on_hit)
	ctx.bus.on(&"stroke.struck", func(data: Dictionary) -> void:
		_balls.struck(int(data.get("ball", -1)), int(data.get("peer", 0))))
	ctx.bus.on(&"mob.impact", _on_impact)
	ctx.bus.on(&"tower.shoved", _on_shoved)
	_tell_rules()


func _physics_process(delta: float) -> void:
	if ctx == null:
		return
	_tell_rules()
	var kolvers := ctx.service(&"kolvers")
	if kolvers == null:
		return
	if ctx.net.is_host():
		_bump(kolvers, delta)
	_shoot(kolvers, delta)


func _tell_rules() -> void:
	var rules := Kern.row(self, _balls.rule_names())
	_balls.set_rules(rules)
	_shots.set_rules(rules)


# --- balls, on the host ------------------------------------------------------------

func _bump(kolvers: Object, delta: float) -> void:
	var balls := ctx.service(&"balls")
	if balls == null:
		return
	var things := PackedFloat64Array()
	for id: int in balls.ball_ids():
		var at: Variant = balls.ball_position(id)
		var moving: Variant = balls.ball_velocity(id)
		if at is Vector3 and moving is Vector3:
			things.append_array([id, at.x, at.y, at.z, moving.x, moving.y, moving.z, balls.ball_mass(id), balls.ball_radius(id)])
	var everybody := PackedFloat64Array()
	for peer: int in kolvers.peer_ids():
		everybody.append_array(_body(kolvers, peer))
	for hit in _hits(_balls.step(things, everybody, delta)):
		balls.deflect_ball(hit["id"], hit["left"])
		ctx.net.broadcast(&"stoot:raak", [hit["peer"], _balls.striker_of(hit["id"]), hit["push"], hit["reel"], hit["pos"]])


## A kolver as the core knows one: see `Body` in slarp/stoot/stoot.slarp.
func _body(kolvers: Object, peer: int) -> PackedFloat64Array:
	var at: Variant = kolvers.position_of(peer)
	if not (at is Vector3):
		return PackedFloat64Array()
	var moving: Vector3 = kolvers.velocity_of(peer)
	var size: Vector2 = kolvers.size_of(peer)
	return PackedFloat64Array([peer, at.x, at.y, at.z, moving.x, moving.y, moving.z, size.x, size.y])


func _hits(rows: PackedFloat64Array) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var names: String = _balls.hit_names()
	var wide := Kern.names(names).size()
	for at in range(0, rows.size(), wide):
		var hit := Kern.read(names, rows, at)
		found.append({
			"peer": int(hit["peer"]), "id": int(hit["id"]), "reel": hit["reel"],
			"push": Vector3(hit["push_x"], hit["push_y"], hit["push_z"]),
			"left": Vector3(hit["left_x"], hit["left_y"], hit["left_z"]),
			"pos": Vector3(hit["x"], hit["y"], hit["z"]),
		})
	return found


## Every peer: a ball hit somebody.
func _on_hit(_sender: int, data: Variant) -> void:
	var peer: int = data[0]
	if peer == ctx.net.local_id():
		_push(data[2], data[3])
	_tell(peer, data[1], &"bal", data[2], data[4])


# --- what every peer sees by itself ---------------------------------------------------

func _shoot(kolvers: Object, delta: float) -> void:
	var towers := ctx.service(&"towers")
	if towers == null:
		return
	var things := PackedFloat64Array()
	var from := {}
	for shot: Dictionary in towers.shots():
		if shot["mass"] > 0.0:
			var at: Vector3 = shot["pos"]
			things.append_array([shot["id"], at.x, at.y, at.z, 0.0, 0.0, 0.0, shot["mass"], 0.0])
			from[shot["id"]] = shot["kind"]
	for hit in _hits(_shots.step(things, _body(kolvers, ctx.net.local_id()), delta)):
		_push(hit["push"], hit["reel"])
		_tell(hit["peer"], 0, StringName("toren.%s" % from[hit["id"]]), hit["push"], hit["pos"])


func _on_impact(data: Dictionary) -> void:
	_burst(data["pos"], data["radius"], _shots.burst_speed(float(data["smak"]), float(data["radius"])), int(data["by"]), &"inslag")


func _on_shoved(data: Dictionary) -> void:
	_burst(data["pos"], data["radius"], data["speed"], 0, StringName("toren.%s" % data["kind"]))


## Something burst or blew here: away from it with the kolver of this peer.
func _burst(at: Vector3, radius: float, speed: float, by: int, source: StringName) -> void:
	var kolvers := ctx.service(&"kolvers")
	var kolver: Loper = kolvers.local_kolver() if kolvers != null else null
	if kolver == null:
		return
	var middle := kolver.global_position + Vector3.UP * kolver.body_height * 0.5
	var told: PackedFloat64Array = _shots.shoved(middle, at, radius, speed)
	if told.is_empty():
		return
	var push := Kern.vector(told, 0)
	_push(push, told[3])
	_tell(ctx.net.local_id(), by, source, push, at)


func _push(push: Vector3, reel: float) -> void:
	var kolvers := ctx.service(&"kolvers")
	if kolvers != null:
		kolvers.launch_local(push, false, reel)


func _tell(peer: int, by: int, source: StringName, push: Vector3, at: Vector3) -> void:
	ctx.bus.emit(&"kolver.pushed", {"peer": peer, "by": by, "source": source, "speed": push.length(), "pos": at, "push": push})
