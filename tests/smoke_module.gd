extends "res://core/module.gd"
## End-to-end check, run headless by tests/smoke.slarp. It is an ordinary module,
## added with --with=smoke:res://tests/smoke_module.gd, and it only uses the
## seam: services, bus events and net events.
##
## Host:    waits for --smoke-reports=N reports, compares them with its own
##          state, prints SMOKE PASS or SMOKE FAIL and exits 0 or 1.
## Client:  --smoke=striker  walks, strikes a ball, waits for it to rest,
##                           blast-jumps, then reports what it saw.
##          --smoke=late     joins afterwards and reports what it was sent.

class ScriptedBrain extends RefCounted:
	var yaw := 0.0
	var pitch := 0.0
	var move := Vector2.ZERO
	var jump := false
	var crouch := false

	func look(_relative: Vector2) -> void:
		pass

	func sample() -> Dictionary:
		return {"move": move, "jump": jump, "crouch": crouch}


var _brain := ScriptedBrain.new()
var _struck_ball := -1
var _reports := 0
var _expected := 1
var _failed := false


func _module_setup() -> void:
	ctx.net.on_event(&"smoke:report", _host_on_report)
	ctx.net.on_event(&"smoke:done", _on_done)
	ctx.bus.on(&"stroke.struck", _on_struck)


func _module_start() -> void:
	if ctx.net.is_host():
		_expected = int(str(ctx.args.get("smoke-reports", 1)))
		print("[smoke] host waits for %d report(s)" % _expected)
	elif str(ctx.args.get("smoke", "striker")) == "late":
		_run_late()
	else:
		_run_striker()


# --- clients ---------------------------------------------------------------

func _run_striker() -> void:
	var kolvers := ctx.service(&"kolvers")
	var stroke := ctx.service(&"stroke")
	var balls := ctx.service(&"balls")
	var blast := ctx.service(&"blast")
	if kolvers == null or stroke == null or balls == null or blast == null:
		_give_up("a service is missing")
		return
	kolvers.set_local_brain(_brain)
	var me := await _wait_for_local(kolvers)
	if me == null:
		_give_up("no local kolver appeared")
		return
	await _sleep(0.8)  # land on the dike

	var start := me.global_position
	_brain.move = Vector2(0, 1)
	await _sleep(0.5)
	_brain.move = Vector2.ZERO
	await _sleep(0.8)
	var walked := start.distance_to(me.global_position)

	# First stroke: a low drive off the dike into the second file of pins.
	var pins := ctx.service(&"pins")
	_brain.yaw = -atan2(1.0, 26.0)
	await _sleep(0.2)
	var bowled: Variant = await _strike_and_wait(stroke, balls, "drijf", 0.3)
	if bowled == null:
		return
	var bowled_ball := _struck_ball

	# Second stroke: a drive straight down the lane, which tees a new ball.
	_brain.yaw = 0.0
	await _sleep(0.2)
	var driven: Variant = await _strike_and_wait(stroke, balls, "drijf", 0.6)
	if driven == null:
		return

	_brain.pitch = -1.4  # look at the ground
	await _sleep(0.3)
	var floor_y := me.global_position.y
	blast.request_blast()
	var peak := floor_y
	for step in 30:
		await _sleep(0.05)
		peak = maxf(peak, me.global_position.y)
	await _sleep(2.0)  # come down and stand still
	_brain.crouch = true
	await _sleep(0.5)

	ctx.net.send_to_host(&"smoke:report", {
		"role": "striker", "ball": _struck_ball, "ball_pos": driven,
		"bowled": bowled_ball, "bowled_pos": bowled,
		"pins_standing": pins.standing_count() if pins != null else -1,
		"kolver_pos": me.global_position, "walked": walked, "blast_rise": peak - floor_y,
		"eye": (kolvers.local_aim()["origin"] as Vector3).y - me.global_position.y,
	})


## Strikes, waits for the host to confirm and for the ball to rest.
## Returns the resting position, or null after giving up.
func _strike_and_wait(stroke: Object, balls: Object, kind: String, power: float) -> Variant:
	_struck_ball = -1
	stroke.request_strike(kind, power)
	var waited := 0.0
	while _struck_ball < 0 and waited < 3.0:
		await _sleep(0.1)
		waited += 0.1
	if _struck_ball < 0:
		_give_up("the host never confirmed the %s stroke" % kind)
		return null
	var rest: Variant = await _wait_for_rest(balls, _struck_ball, 30.0)
	if rest == null:
		_give_up("the %s ball never came to rest" % kind)
	return rest


func _run_late() -> void:
	var kolvers := ctx.service(&"kolvers")
	var balls := ctx.service(&"balls")
	var pins := ctx.service(&"pins")
	if kolvers == null or balls == null:
		_give_up("a service is missing")
		return
	var me := await _wait_for_local(kolvers)
	if me == null:
		_give_up("no local kolver appeared")
		return
	await _sleep(1.5)
	var ids: Array = balls.ball_ids()
	var report := {
		"role": "late", "balls": ids.size(), "kolvers": kolvers.kolver_count(),
		"pins": pins.pin_count() if pins != null else -1,
		"pins_standing": pins.standing_count() if pins != null else -1,
	}
	if not ids.is_empty():
		report["ball"] = ids[0]
		report["ball_pos"] = balls.ball_position(ids[0])
	ctx.net.send_to_host(&"smoke:report", report)


func _on_struck(data: Dictionary) -> void:
	if int(data.get("peer", 0)) == ctx.net.local_id():
		_struck_ball = int(data.get("ball", -1))


func _on_done(_sender: int, data: Variant) -> void:
	var verdict: Dictionary = data
	var passed: bool = verdict.get("ok", false)
	print("[smoke] host says: ", "ok" if passed else "failed")
	get_tree().quit(0 if passed else 1)


func _give_up(reason: String) -> void:
	print("[smoke] client gives up: ", reason)
	get_tree().quit(1)


func _wait_for_local(kolvers: Object) -> Node3D:
	for attempt in 50:
		var found: Variant = kolvers.local_kolver()
		if found != null:
			return found
		await _sleep(0.1)
	return null


## Returns the resting position, or null on timeout.
func _wait_for_rest(balls: Object, id: int, timeout: float) -> Variant:
	var last: Variant = balls.ball_position(id)
	var still := 0.0
	var waited := 0.0
	while waited < timeout:
		await _sleep(0.25)
		waited += 0.25
		var now: Variant = balls.ball_position(id)
		if now == null or last == null:
			return null
		var moved: float = (now as Vector3).distance_to(last)
		still = still + 0.25 if moved < 0.01 else 0.0
		last = now
		if still >= 1.0:
			return now
	return null


func _sleep(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


# --- host ------------------------------------------------------------------

func _host_on_report(sender: int, data: Variant) -> void:
	var report: Dictionary = data
	var role := str(report.get("role", "?"))
	var problems: Array[String] = []
	var kolvers := ctx.service(&"kolvers")
	var balls := ctx.service(&"balls")
	var pins := ctx.service(&"pins")

	if report.has("ball"):
		var ball_id := int(report["ball"])
		var mine: Variant = balls.ball_position(ball_id)
		if mine == null or report.get("ball_pos") == null:
			problems.append("ball %d is unknown on one side" % ball_id)
		else:
			var here: Vector3 = mine
			var there: Vector3 = report["ball_pos"]
			var apart := here.distance_to(there)
			print("[smoke] %s: ball %d rests at %s, host and client %.3f m apart" % [role, ball_id, here, apart])
			if apart > 0.25:
				problems.append("ball position differs by %.2f m" % apart)
	else:
		problems.append("no ball reported")

	if role == "striker":
		var walked := float(report.get("walked", 0.0))
		var rise := float(report.get("blast_rise", 0.0))
		var seen: Variant = kolvers.position_of(sender)
		var claimed: Vector3 = report.get("kolver_pos", Vector3.ZERO)
		var apart := 999.0 if seen == null else (seen as Vector3).distance_to(claimed)
		var travelled := 0.0
		if report.get("ball_pos") != null:
			travelled = (report["ball_pos"] as Vector3).distance_to(claimed)
		print("[smoke] striker: walked %.2f m, blast rise %.2f m, ball %.1f m away, kolver %.3f m apart" % [walked, rise, travelled, apart])
		if report.get("bowled_pos") != null:
			var bowled_here: Variant = balls.ball_position(int(report["bowled"]))
			var bowled_apart := 999.0 if bowled_here == null else (bowled_here as Vector3).distance_to(report["bowled_pos"])
			print("[smoke] striker: bowled ball %d, host and client %.3f m apart" % [int(report["bowled"]), bowled_apart])
			if bowled_apart > 0.25:
				problems.append("bowled ball differs by %.2f m" % bowled_apart)
		if pins != null:
			var pin_total: int = pins.pin_count()
			var standing: int = pins.standing_count()
			print("[smoke] striker: %d of %d pins standing on host, client sees %s" % [standing, pin_total, report.get("pins_standing")])
			if standing >= pin_total:
				problems.append("the bowled ball knocked no pin over")
			if absi(int(report.get("pins_standing", -1)) - standing) > 1:
				problems.append("standing pins %s, host has %d" % [report.get("pins_standing"), standing])
		var eye_here := 0.0 if seen == null else (kolvers.eye_of(sender) as Vector3).y - (seen as Vector3).y
		print("[smoke] striker: crouched with eyes at %.2f m, host has %.2f m" % [float(report.get("eye", 0.0)), eye_here])
		if eye_here > 1.0 or absf(eye_here - float(report.get("eye", 0.0))) > 0.01:
			problems.append("crouch did not reach the host")
		if walked < 1.0:
			problems.append("kolver barely moved (%.2f m)" % walked)
		if rise < 1.0:
			problems.append("blast did not lift the kolver (%.2f m)" % rise)
		if travelled < 8.0:
			problems.append("ball went only %.1f m" % travelled)
		if apart > 0.6:
			problems.append("kolver position differs by %.2f m" % apart)
	elif role == "late":
		var ball_total: int = balls.ball_count()
		var kolver_total: int = kolvers.kolver_count()
		print("[smoke] late: sees %s balls, %s kolvers, %s pins (%s standing)" % [report.get("balls"), report.get("kolvers"), report.get("pins"), report.get("pins_standing")])
		if int(report.get("balls", -1)) != ball_total:
			problems.append("ball count %s, host has %d" % [report.get("balls"), ball_total])
		if int(report.get("kolvers", -1)) != kolver_total:
			problems.append("kolver count %s, host has %d" % [report.get("kolvers"), kolver_total])
		if pins != null:
			var pin_total: int = pins.pin_count()
			var standing: int = pins.standing_count()
			if int(report.get("pins", -1)) != pin_total:
				problems.append("pin count %s, host has %d" % [report.get("pins"), pin_total])
			if absi(int(report.get("pins_standing", -1)) - standing) > 1:
				problems.append("standing pins %s, host has %d" % [report.get("pins_standing"), standing])

	_reports += 1
	if not problems.is_empty():
		_failed = true
	print("[smoke] %s: %s" % [role, "ok" if problems.is_empty() else "; ".join(problems)])
	ctx.net.send_to(sender, &"smoke:done", {"ok": problems.is_empty()})
	if _reports >= _expected:
		print("SMOKE FAIL" if _failed else "SMOKE PASS")
		await _sleep(0.5)
		get_tree().quit(1 if _failed else 0)
