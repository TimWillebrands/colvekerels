extends "res://core/module.gd"
## Two peers watch each other's figure move. Run by tests/figuur_net.slarp.
##
## Each peer drives its own kolver through the same round, again and again:
## run, jump, wind up, strike. Meanwhile it watches the other peer's kolver
## and ticks off what its figure showed: running, the air pose, the wind-up
## and the swing. A peer that saw all four says so to the other; when both
## have, each prints FIGUUR NET PASS and quits. After `--figuur-net-seconds`
## (default 40) without that it prints FIGUUR NET FAIL and what it missed.
##
##   --figuur-net=mepper|bouwkundige   the class this peer picks

class ScriptedBrain extends RefCounted:
	var yaw := 0.0
	var pitch := 0.0
	var move := Vector2.ZERO
	var jump := false

	func look(_relative: Vector2) -> void:
		pass

	func sample() -> Dictionary:
		return {"move": move, "jump": jump, "crouch": false, "sprint": false}


var _brain := ScriptedBrain.new()
var _seen := {"running": false, "air": false, "windup": false, "swing": false}
var _i_saw_all := false
var _other_saw_all := false
var _over := false


func _module_setup() -> void:
	ctx.net.on_event(&"figuurnet:seen", _on_seen)


func _module_start() -> void:
	var kolvers := ctx.service(&"kolvers")
	var classes := ctx.service(&"classes")
	var stroke := ctx.service(&"stroke")
	var me := ctx.net.local_id()
	while kolvers.local_kolver() == null or kolvers.kolver_count() < 2:
		await get_tree().physics_frame
	_brain.yaw = kolvers.local_kolver().yaw
	kolvers.set_local_brain(_brain)
	classes.request_class(str(ctx.args.get("figuur-net", "mepper")))
	_give_up_after(float(str(ctx.args.get("figuur-net-seconds", 40.0))))

	while not _over:
		_brain.move = Vector2(0, 1)
		await _wait(0.8)
		_brain.jump = true
		await _wait(0.1)
		_brain.jump = false
		await _wait(0.9)
		# Turn around, so the round stays where it started.
		_brain.move = Vector2.ZERO
		_brain.yaw = wrapf(_brain.yaw + PI, -PI, PI)
		ctx.bus.emit(&"stroke.windup", {"peer": me, "charge": 1.0})
		await _wait(0.7)
		ctx.bus.emit(&"stroke.windup", {"peer": me, "charge": 0.0})
		stroke.request_strike(stroke.current_kind(), 1.0)
		await _wait(0.9)


func _process(_delta: float) -> void:
	if _over or ctx == null:
		return
	var figure := _other_figure()
	if figure == null:
		return
	var shown: Dictionary = figure.state()
	_seen["running"] = _seen["running"] or float(shown["move"]) > 0.9
	_seen["air"] = _seen["air"] or float(shown["air"]) > 0.9
	_seen["windup"] = _seen["windup"] or float(shown["windup"]) > 0.9
	_seen["swing"] = _seen["swing"] or figure.is_gesturing(&"slag")
	if not _i_saw_all and not _seen.values().has(false):
		_i_saw_all = true
		print("[figuurnet] saw the other run, jump, wind up and swing")
		if ctx.net.is_host():
			ctx.net.broadcast(&"figuurnet:seen", null, false)
		else:
			ctx.net.send_to_host(&"figuurnet:seen")
		_maybe_pass()


## The figure of the first kolver that is not ours, or null.
func _other_figure() -> Node3D:
	var kolvers := ctx.service(&"kolvers")
	if kolvers == null:
		return null
	for peer_id: int in kolvers.peer_ids():
		if peer_id == ctx.net.local_id():
			continue
		var kolver := (kolvers as Node).get_node_or_null("Kolver%d" % peer_id)
		if kolver != null and kolver.has_method(&"figure"):
			return kolver.figure()
	return null


func _on_seen(_sender: int, _data: Variant) -> void:
	_other_saw_all = true
	_maybe_pass()


func _maybe_pass() -> void:
	if _over or not (_i_saw_all and _other_saw_all):
		return
	_over = true
	print("FIGUUR NET PASS")
	# Leave a moment for the other peer to get our word.
	await _wait(0.5)
	get_tree().quit(0)


func _give_up_after(seconds: float) -> void:
	await _wait(seconds)
	if _over:
		return
	_over = true
	var missed: Array[String] = []
	for what: String in _seen:
		if not _seen[what]:
			missed.append(what)
	print("FIGUUR NET FAIL: never saw %s; the other %s" % [
		", ".join(missed) if not missed.is_empty() else "nothing amiss",
		"saw all of ours" if _other_saw_all else "did not see all of ours"])
	get_tree().quit(1)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout
