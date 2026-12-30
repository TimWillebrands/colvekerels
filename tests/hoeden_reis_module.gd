extends "res://core/module.gd"
## Hats on a journey: a host and two clients travel from one ruleset to
## another, and everybody must wear in the second match what they wore in the
## first: the hat they were given, or the one they took. Run by
## tests/hoeden_reis_net.slarp, with the hoeden module.
##
##   --hoeden-reis=host|a|b    b takes the bloempot in the first match; the
##                             host travels and gives the verdict: HOEDEN
##                             REIS PASS or FAIL

const NEXT := "res://tests/reis_b.tscn"
const FIGURE := "Rig/Lijf/Figuur"
const TAKEN := "bloempot"
const PLAYERS := 3

var _role := ""
## In ctx.session: {matches: int, worn: String}; worn is what everybody wore
## in the first match, as _worn() says it.
var _mine: Dictionary
var _reports := 0
var _failed := false


func _module_setup() -> void:
	_role = str(ctx.args.get("hoeden-reis", "host"))
	if not ctx.session.has("hoedenreis"):
		ctx.session["hoedenreis"] = {"matches": 0, "worn": ""}
	_mine = ctx.session["hoedenreis"]
	_mine["matches"] = int(_mine["matches"]) + 1
	ctx.net.on_event(&"hoedenreis:report", _host_on_report)
	ctx.net.on_host_event(&"hoedenreis:done", _on_done)


func _module_start() -> void:
	var hats := ctx.service(&"hats")
	var kolvers := ctx.service(&"kolvers")
	while kolvers.local_kolver() == null or kolvers.kolver_count() < PLAYERS:
		await get_tree().physics_frame
	await _ticks(30)
	if int(_mine["matches"]) == 1:
		if _role == "b":
			hats.request_hat(TAKEN)
		await _ticks(60)
		_mine["worn"] = _worn()
		print("[hoedenreis] %s in the first match: %s" % [_role, _worn(false)])
		var seen := {}
		for peer_id: int in kolvers.peer_ids():
			seen[hats.hat_of(peer_id)] = true
		_check(seen.size() == PLAYERS and not seen.has(""), "three players wear three hats")
		if _role == "b":
			_check(hats.hat_of(ctx.net.local_id()) == TAKEN, "b took the %s (%s)" % [TAKEN, hats.hat_of(ctx.net.local_id())])
		if ctx.net.is_host():
			await _ticks(30)
			_check(ctx.travel(NEXT), "the journey begins")
		return
	var now := _worn()
	print("[hoedenreis] %s after the journey: %s" % [_role, _worn(false)])
	_check(now == str(_mine["worn"]), "everybody has the hat and the face of before the journey")
	if ctx.net.is_host():
		_host_on_report(ctx.net.local_id(), now)
	else:
		ctx.net.send_to_host(&"hoedenreis:report", now + (" (%s saw a problem)" % _role if _failed else ""))


func _host_on_report(sender: int, data: Variant) -> void:
	if str(data) != _worn():
		print("[hoedenreis] FAIL a peer reports %s, the host sees %s" % [data, _worn()])
		_failed = true
	_reports += 1
	if _reports < PLAYERS:
		return
	print("HOEDEN REIS FAIL" if _failed else "HOEDEN REIS PASS")
	ctx.net.broadcast(&"hoedenreis:done", null, false)
	# The clients go first, or they would see the host leave.
	for tick in 240:
		if ctx.net.ready_peers().size() <= 1:
			break
		await get_tree().physics_frame
	await _ticks(10)
	get_tree().quit(1 if _failed else 0)


func _on_done(_sender: int, _data: Variant) -> void:
	get_tree().quit(1 if _failed else 0)


## Who wears which hat and face, and what their dolls show here. A face given
## by the host follows from the peer's id, which differs per run: leave the
## faces out of what is printed, so that the log is the same every run.
func _worn(with_faces := true) -> String:
	var hats := ctx.service(&"hats")
	var ids: Array = ctx.service(&"kolvers").peer_ids()
	ids.sort()
	var parts: Array[String] = []
	for peer_id: int in ids:
		var kolver := (ctx.service(&"kolvers") as Node).get_node_or_null("Kolver%d" % peer_id)
		var figure := kolver.get_node_or_null(FIGURE) if kolver != null else null
		var look: Dictionary = figure.call(&"look") if figure != null and figure.has_method(&"look") else {}
		var hat := look.get("hat") as Node
		var on_doll := hat.scene_file_path.get_file().get_basename().trim_prefix("hoed_") if hat != null else ""
		if with_faces:
			parts.append("%d %s/%d pop %s/%d" % [peer_id, hats.hat_of(peer_id), hats.face_of(peer_id), on_doll, int(look.get("face", 0))])
		else:
			parts.append("%d %s pop %s" % [peer_id, hats.hat_of(peer_id), on_doll])
	return " | ".join(parts)


func _check(ok: bool, what: String) -> void:
	print("[hoedenreis] %s %s: %s" % ["ok  " if ok else "FAIL", _role, what])
	if not ok:
		_failed = true


func _ticks(count: int) -> void:
	for tick in count:
		await get_tree().physics_frame
