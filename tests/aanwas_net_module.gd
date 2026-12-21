extends "res://core/module.gd"
## Host, client and late joiner agree on classes, levels, web nodes, mods and
## team nodes. Run by tests/aanwas_net.sh, with the ambachten and aanwas
## modules.
##
## Host:   --aanwas-net=host    picks Mepper and takes a node of the web; on
##                              the client's word it stands in for the game:
##                              damage by the client and a flawless wave. It
##                              compares every report with what it knows
##                              itself, prints AANWAS NET PASS or FAIL after
##                              two reports. The second report must come from
##                              a peer that joined after the first.
## Client: --aanwas-net=client  picks Bouwkundige, takes two nodes, buys the
##                              windmolen for the team, then becomes a Mepper
##                              (every point back, the start moves) and takes
##                              the node that makes it run faster. Checks its
##                              own run speed, reports, stays.
## Late:   --aanwas-net=late    joins afterwards and reports what it was sent.

var _role := "host"
var _reports := 0
var _failed := false
var _joined_after_report: Array[int] = []  # host: peers that joined after the first report


func _module_setup() -> void:
	_role = str(ctx.args.get("aanwas-net", "host"))
	ctx.net.on_event(&"aanwasnet:feed", _host_on_feed)
	ctx.net.on_event(&"aanwasnet:report", _host_on_report)
	ctx.net.on_event(&"aanwasnet:done", _on_done)
	ctx.net.peer_joined.connect(func(peer: int) -> void:
		if _reports > 0:
			_joined_after_report.append(peer))


func _module_start() -> void:
	if _role == "host":
		_run_host()
	elif _role == "client":
		_run_client()
	else:
		_run_late()


func _run_host() -> void:
	var classes := ctx.service(&"classes")
	var progress := ctx.service(&"progress")
	await _ticks(5)
	classes.request_class("mepper")
	await _ticks(2)
	progress.request_web_node(_first_available(progress, ctx.net.local_id()))
	print("[aanwasnet] host ready")


func _host_on_feed(sender: int, _data: Variant) -> void:
	ctx.bus.emit(&"mob.hit", {"id": 1, "kind": "kaasdief", "pos": Vector3.ZERO, "amount": 600.0, "by": sender, "source": &"bal", "left": 0.0})
	ctx.bus.emit(&"waves.cleared", {"wave": 1, "of": 6, "flawless": true})


func _host_on_report(sender: int, data: Variant) -> void:
	var mine := _summary()
	var theirs := str(data)
	var same := mine == theirs
	print("[aanwasnet] report from %d %s" % [sender, "agrees" if same else "DIFFERS"])
	print("[aanwasnet]   host: %s" % mine)
	if not same:
		print("[aanwasnet]   them: %s" % theirs)
		_failed = true
	if _reports > 0 and not _joined_after_report.has(sender):
		print("[aanwasnet] report from %d, which joined before the client reported: it is no late joiner" % sender)
		_failed = true
	_reports += 1
	if _reports >= 2:
		print("AANWAS NET FAIL" if _failed else "AANWAS NET PASS")
		# One at a time, and quit once they have gone: a peer that is leaving
		# while another one is told about it makes ENet complain.
		for peer_id in ctx.net.ready_peers():
			if peer_id == ctx.net.local_id():
				continue
			ctx.net.send_to(peer_id, &"aanwasnet:done")
			for tick in 120:
				if not ctx.net.ready_peers().has(peer_id):
					break
				await get_tree().physics_frame
			await _ticks(10)
		get_tree().quit(1 if _failed else 0)


func _run_client() -> void:
	var classes := ctx.service(&"classes")
	var progress := ctx.service(&"progress")
	var kolvers := ctx.service(&"kolvers")
	while kolvers.local_kolver() == null:
		await get_tree().physics_frame
	await _ticks(10)
	var me := ctx.net.local_id()
	var mods := ctx.service(&"mods")
	classes.request_class("bouwkundige")
	while _held(progress, me) != [_start(progress, me, "bouwkundige")]:
		await get_tree().physics_frame
	progress.request_web_node(_first_available(progress, me))
	ctx.net.send_to_host(&"aanwasnet:feed")
	while progress.level(me) < 2 or progress.team_points() < 2 or _held(progress, me).size() != 2:
		await get_tree().physics_frame
	progress.request_web_node(_first_available(progress, me))
	progress.request_team_node("windmolen")
	while _held(progress, me).size() < 3 or not progress.unlocked("windmolen"):
		await get_tree().physics_frame
	var earned: int = progress.points(me) + 2
	classes.request_class("mepper")
	while _held(progress, me) != [_start(progress, me, "mepper")]:
		await get_tree().physics_frame
	if progress.points(me) != earned:
		print("[aanwasnet] the class change did not give every point back: %d, wanted %d" % [progress.points(me), earned])
		_failed = true
	progress.request_web_node("aanloop")
	while not _held(progress, me).has("aanloop"):
		await get_tree().physics_frame
	await _ticks(10)
	var speed: float = kolvers.local_kolver().config.max_speed
	var wanted: float = 7.0 * (1.0 + mods.total(me, &"loop.snelheid"))
	print("[aanwasnet] client run speed %.2f, wanted %.2f (base 7 with the web's loop.snelheid)" % [speed, wanted])
	if absf(speed - wanted) > 0.01 or mods.total(me, &"loop.snelheid") <= 0.0:
		print("[aanwasnet] client run speed is wrong")
		_failed = true
	_report()
	print("[aanwasnet] REPORTED at host tick %d" % int(ctx.net.host_tick()))


func _run_late() -> void:
	var kolvers := ctx.service(&"kolvers")
	while kolvers.local_kolver() == null:
		await get_tree().physics_frame
	await _ticks(30)
	_report()


func _report() -> void:
	var summary := _summary()
	if _failed:
		summary += " (client saw a problem)"
	print("[aanwasnet] %s reports: %s" % [_role, summary])
	ctx.net.send_to_host(&"aanwasnet:report", summary)


func _on_done(_sender: int, _data: Variant) -> void:
	get_tree().quit(1 if _failed else 0)


## Everything the peers should agree on, for every peer with a kolver.
func _summary() -> String:
	var classes := ctx.service(&"classes")
	var progress := ctx.service(&"progress")
	var mods := ctx.service(&"mods")
	var kolvers := ctx.service(&"kolvers")
	var ids: Array = kolvers.peer_ids()
	ids.sort()
	var parts: Array[String] = []
	for peer_id: int in ids:
		var held := _held(progress, peer_id)
		held.sort()
		parts.append("%s L%d P%d [%s] schade%.2f korting%.2f snelheid%.2f" % [
			classes.class_of(peer_id), progress.level(peer_id), progress.points(peer_id), ",".join(held),
			mods.total(peer_id, &"slag.schade"), mods.total(peer_id, &"bouw.korting"), mods.total(peer_id, &"loop.snelheid"),
		])
	var bought: Array[String] = []
	for node: Dictionary in progress.team_nodes():
		if node["bought"]:
			bought.append(node["id"])
	parts.append("team %d %s" % [progress.team_points(), ",".join(bought)])
	return " | ".join(parts)


func _held(progress: Object, peer_id: int) -> Array:
	return progress.web_nodes(peer_id).filter(func(n: Dictionary) -> bool: return n["taken"]).map(func(n: Dictionary) -> String: return n["id"])


func _start(progress: Object, peer_id: int, kind: String) -> String:
	for node: Dictionary in progress.web_nodes(peer_id):
		if node["start_for"] == kind:
			return node["id"]
	return ""


func _first_available(progress: Object, peer_id: int) -> String:
	for node: Dictionary in progress.web_nodes(peer_id):
		if node["available"]:
			return node["id"]
	return ""


func _ticks(count: int) -> void:
	for tick in count:
		await get_tree().physics_frame
