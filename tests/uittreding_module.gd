extends "res://core/module.gd"
## Checks the mind that leaves at the top of a Boogslag (modules/uittreding), on a floor
## of its own far above the level:
##
##   godot --headless --fixed-fps 60 --path . -- --solo --ruleset=res://tests/oefenkaal.tscn \
##     --level=res://tests/oefenbaan.tscn --with=geesten:res://modules/geesten/geesten.tscn \
##     --with=uittreding:res://modules/uittreding/uittreding.tscn --with=test:res://tests/uittreding_module.gd
##
## Without the bonus nothing happens. With it the mind is where the ball turns, looking
## down, and the body kneels and stays where it is. A look costs nothing. Bolts go one
## after another, burst on the ground and hurt a spirit there, and when they are gone
## the mind comes back and has to rest. A low stroke takes nobody along, and a daze
## calls the mind back.
## Prints UITTREDING PASS or UITTREDING FAIL and exits 0 or 1. Two players:
## tests/uittreding_net.slarp.

const Layers = preload("res://core/layers.gd")
const BASE := Vector3(0.0, 300.0, 0.0)

class StillBrain extends RefCounted:
	var yaw := 0.0
	var pitch := 0.0
	var move := Vector2.ZERO

	func look(_relative: Vector2) -> void:
		pass

	func sample() -> Dictionary:
		return {"move": move, "jump": false, "crouch": false, "sprint": false}


var _brain := StillBrain.new()
var _failed := false
var _struck: Array[Dictionary] = []
var _impacts: Array[Dictionary] = []
var _hits: Array[Dictionary] = []
var _left: Array[Dictionary] = []
var _back: Array[Dictionary] = []
var _kolvers: Object
var _balls: Object
var _stroke: Object
var _ascent: Object
var _kolver: Node3D


func _module_setup() -> void:
	ctx.bus.on(&"stroke.struck", func(data: Dictionary) -> void: _struck.append(data))
	ctx.bus.on(&"mob.impact", func(data: Dictionary) -> void: _impacts.append(data))
	ctx.bus.on(&"mob.hit", func(data: Dictionary) -> void: _hits.append(data))
	ctx.bus.on(&"mind.left", func(data: Dictionary) -> void: _left.append(data))
	ctx.bus.on(&"mind.back", func(data: Dictionary) -> void: _back.append(data))


func _module_start() -> void:
	_kolvers = ctx.service(&"kolvers")
	_balls = ctx.service(&"balls")
	_stroke = ctx.service(&"stroke")
	_ascent = ctx.service(&"ascent")
	_kolvers.set_local_brain(_brain)
	while _kolvers.local_kolver() == null:
		await get_tree().physics_frame
	_kolver = _kolvers.local_kolver()
	var ground := StaticBody3D.new()
	ground.collision_layer = Layers.WORLD
	ground.position = BASE + Vector3(0, -0.5, 0)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(300, 1, 300)
	shape.shape = box
	ground.add_child(shape)
	add_child(ground)
	await _ticks(2)

	await _without_it()
	ctx.grant(ctx.net.local_id(), &"test", {"boog.uittreding": 1.0})
	await _a_look()
	await _a_low_one()
	await _a_daze()
	await _bolts()
	await _rested()
	await _at_a_spirit()
	print("UITTREDING FAIL" if _failed else "UITTREDING PASS")
	get_tree().quit(1 if _failed else 0)


func _without_it() -> void:
	await _strikes(1.0)
	await _ticks(200)
	_expect("without the bonus the mind stays", _left.is_empty() and not _kolvers.mind_away(), _left)


## Nothing thrown: seen the map, and no rest for it.
func _a_look() -> void:
	var ball := await _strikes(1.0)
	var top := -INF
	for tick in 300:
		await _ticks(1)
		if not _left.is_empty():
			break
		top = maxf(top, _balls.ball_position(ball).y)
	_expect("at the top of the arc", _left.size() == 1 and _left[0]["pos"].y > BASE.y + 6.0 and absf(_left[0]["pos"].y - top) < 0.3, [_left, top])
	_expect("the mind is away", _kolvers.mind_away() and _ascent.state()["away"], _ascent.state())
	await _ticks(40)
	var gaze: Transform3D = _ascent.gaze()
	_expect("it looks down from there", gaze.origin.distance_to(_left[0]["pos"]) < 1.0 and gaze.basis.z.y > 0.9, gaze)
	_ascent.look(Vector2(0.4, 0.3))
	_expect("and looks about, but never up", _ascent.gaze().basis.z.y > 0.9 and absf(angle_difference(_ascent.gaze().basis.get_euler().y, gaze.basis.get_euler().y)) > 0.3, _ascent.gaze().basis.get_euler())
	_ascent.look(Vector2(0.0, -3.0))
	_expect("no higher than a bolt can go", is_equal_approx(_ascent.gaze().basis.get_euler().x, deg_to_rad(_ascent.highest_deg)), _ascent.gaze().basis.get_euler())
	var lay := _kolver.global_position
	_brain.move = Vector2(0, 1)
	await _ticks(60)
	_expect("the body kneels and stays", _kolver.global_position.distance_to(lay) < 0.05 and _kolvers.crouched_of(ctx.net.local_id()), _kolver.global_position)
	_brain.move = Vector2.ZERO
	await _ticks(180)
	_expect("and then it is back", _back.size() == 1 and not _kolvers.mind_away(), _back)
	_expect("a look needs no rest", _ascent.state()["left"] <= 0.0, _ascent.state())


func _a_low_one() -> void:
	await _strikes(0.3)
	await _ticks(150)
	_expect("a low stroke takes nobody along", _left.is_empty(), _left)


func _a_daze() -> void:
	await _strikes(1.0)
	await _out()
	ctx.bus.emit(&"kolver.dazed", {"peer": ctx.net.local_id(), "seconds": 0.3, "by": 0})
	await _ticks(3)
	_expect("a daze calls the mind back", _back.size() == 1 and not _kolvers.mind_away() and not _ascent.state()["away"], _back)
	_expect("and then it throws no more", not _ascent.throw_bolt(Vector3.DOWN), _ascent.state())


func _bolts() -> void:
	await _strikes(1.0)
	await _out()
	_struck.clear()
	_impacts.clear()
	var from: Vector3 = _left[0]["pos"]
	var began := Engine.get_physics_frames()
	var asked := 0
	while _kolvers.mind_away() and asked < 600:
		_ascent.throw_bolt(Vector3(0.1, -1, 0))
		asked += 1
		await _ticks(1)
	var seconds := float(Engine.get_physics_frames() - began) / 60.0
	var mine := _struck.filter(func(data: Dictionary) -> bool: return data["kind"] == "schicht")
	_expect("eight bolts and no more", mine.size() == 8, mine.size())
	_expect("one after another, and then back", seconds > 7 * 0.19 and seconds < 3.5, "%.2f s" % seconds)
	await _ticks(60)
	var under := _impacts.filter(func(data: Dictionary) -> bool: return absf(data["pos"].y - BASE.y) < 0.5 and absf(data["pos"].x - from.x) < 5.0)
	_expect("each bursts on the ground below", under.size() >= 8, under.size())
	var small: float = under[0]["radius"]
	_expect("smaller than the ball itself does", small > 1.0 and small < 3.0, small)
	_expect("now the mind has to rest", _ascent.state()["left"] > 5.0, _ascent.state())


func _rested() -> void:
	await _strikes(1.0)
	await _ticks(180)
	_expect("not again while it rests", _left.is_empty(), _left)
	await _ticks(720)
	await _strikes(1.0)
	await _out()
	_expect("and again after it", _left.size() == 1, _left.size())
	await _ticks(260)


## A spirit under the arc, on the road of the level.
func _at_a_spirit() -> void:
	var mobs := ctx.service(&"mobs")
	var spirit: int = mobs.stand(mobs.kinds()[0], 0, 12.0, 0.0, 500.0)
	await _ticks(2)
	var there: Vector3 = mobs.position_of(spirit)
	# The ball turns at some metres along the way; stand that far from it.
	_kolver.teleport(Transform3D(Basis.IDENTITY, there + Vector3(0, 1.0, 20.0)))
	await _ticks(60)
	await _strikes(0.8, false)
	await _out()
	_hits.clear()
	for tick in 200:
		if not _kolvers.mind_away():
			break
		_ascent.throw_bolt(there - _left[0]["pos"])
		await _ticks(1)
	await _ticks(60)
	var by_bolt := _hits.filter(func(data: Dictionary) -> bool: return data["id"] == spirit)
	var total := 0.0
	for hit: Dictionary in by_bolt:
		total += hit["amount"]
	_expect("bolts hurt a spirit under them", by_bolt.size() >= 6 and total > 40.0, "%d hits, %.0f damage" % [by_bolt.size(), total])


# --- help ----------------------------------------------------------------------

## A Boogslag with this much wind-up, as soon as the club has rested. Gives the ball.
func _strikes(power: float, stand := true) -> int:
	if stand:
		_kolver.velocity = Vector3.ZERO
		_kolver.teleport(Transform3D(Basis.IDENTITY, BASE + Vector3(0, 0.05, 0)))
	while _stroke.cooldown()["left"] > 0.0:
		await _ticks(1)
	await _ticks(20)
	_struck.clear()
	_left.clear()
	_back.clear()
	_stroke.request_strike("boog", power)
	await _ticks(2)
	return _struck[0]["ball"] if not _struck.is_empty() else -1


func _out() -> void:
	for tick in 300:
		if not _left.is_empty():
			return
		await _ticks(1)


func _ticks(count: int) -> void:
	for tick in count:
		await get_tree().physics_frame


func _expect(what: String, ok: bool, seen: Variant) -> void:
	print("[uittreding] %s: %s (%s)" % ["ok" if ok else "FAIL", what, seen])
	_failed = _failed or not ok
