extends "res://core/module.gd"
## Host, client and a later joiner agree on who wears which hat and which
## face, and each sees the others' dolls wear them. Run by tests/hoeden_net.slarp,
## with the ambachten, aanwas and hoeden modules.
##
## Host:   --hoeden-net=host    wears the first hat, picks a class, grows to level 2
##                              and takes two nodes of the web. It
##                              compares every report with what it sees
##                              itself. After the client's report it lets the
##                              client go, whose hat must come free. The
##                              second report must come from a peer that
##                              joined after the first. Prints HOEDEN NET
##                              PASS or FAIL.
## Client: --hoeden-net=client  never played: its file gets a face. It gets
##                              the first free hat, is refused the host's,
##                              takes the theepot and face 555, sees both
##                              dolls wear theirs, reports, and leaves when
##                              told.
## Late:   --hoeden-net=late    comes when the client has left, with the
##                              client's file: it must arrive with the
##                              theepot and face 555 without asking again.

const Args = preload("res://core/args.gd")
const FIGURE := "Rig/Lijf/Figuur"
const CHOSEN_HAT := "theepot"
const CHOSEN_FACE := 555
## The nodes the host takes, and what its doll must show of them on every
## peer, as _growth_on() says it: smidsvuur gives an apron, vaste_hand arms.
const TAKEN: Array[String] = ["smidsvuur", "vaste_hand"]
const HOST_GROWTH := "2 Schort 1.08"
const BLANK_GROWTH := "0 - 1.00"

var _role := "host"
var _failed := false
var _reports := 0
var _joined_after_report: Array[int] = []  # host: peers that joined after the first report
## Peers that took their hat off (they left), with whether the chosen hat was
## free at that moment.
var _left: Dictionary = {}


func _module_setup() -> void:
	_role = str(ctx.args.get("hoeden-net", "host"))
	ctx.net.on_event(&"hoedennet:report", _host_on_report)
	ctx.net.on_host_event(&"hoedennet:done", _on_done)
	ctx.net.peer_joined.connect(func(peer: int) -> void:
		if _reports > 0:
			_joined_after_report.append(peer))
	ctx.bus.on(&"hat.changed", func(data: Dictionary) -> void:
		if data["hat"] == "" and int(data["face"]) == 0:
			_left[int(data["peer"])] = _worn_by(CHOSEN_HAT) == 0)


func _module_start() -> void:
	if _role == "host":
		_run_host()
	elif _role == "client":
		_run_client()
	else:
		_run_late()


func _run_host() -> void:
	var hats := ctx.service(&"hats")
	var progress := ctx.service(&"progress")
	var me := ctx.net.local_id()
	await _kolvers(1)
	await _ticks(5)
	_check(hats.hat_of(me) == _kind(0), "the host wears the first hat (%s)" % hats.hat_of(me))
	for attempt in 200:
		if int(progress.level(me)) >= 2:
			break
		ctx.bus.emit(&"tower.built", {"by": me, "pos": Vector3.ZERO})
		await _ticks(2)
	_check(int(progress.level(me)) == 2, "the host grows to level 2 (%d)" % int(progress.level(me)))
	ctx.service(&"classes").request_class("mepper")
	await _ticks(10)
	for id in TAKEN:
		progress.request_web_node(id)
		await _ticks(5)
	# The doll takes its time to change (change_seconds of pop.gd).
	await _ticks(60)
	_check(_growth_on(me) == HOST_GROWTH, "and its doll shows the two nodes it takes (%s)" % _growth_on(me))
	print("[hoedennet] host ready at tick %d" % ctx.net.tick())


func _host_on_report(sender: int, data: Variant) -> void:
	var hats := ctx.service(&"hats")
	var mine := _summary()
	var theirs := str(data)
	print("[hoedennet] report from %d %s" % [sender, "agrees" if mine == theirs else "DIFFERS"])
	print("[hoedennet]   host: %s" % mine)
	if mine != theirs:
		print("[hoedennet]   them: %s" % theirs)
		_failed = true
	_reports += 1
	if _reports == 1:
		_check(hats.hat_of(sender) == CHOSEN_HAT and hats.face_of(sender) == CHOSEN_FACE, "the host knows what the client chose (%s, %d)" % [hats.hat_of(sender), hats.face_of(sender)])
		# The client leaves; the late joiner comes at that tick.
		ctx.net.send_to(sender, &"hoedennet:done")
		return
	_check(_joined_after_report.has(sender), "the second report is from a peer that joined after the first")
	_check(_left.size() == 1 and _left.values() == [true], "the client left, and its hat came free (%s)" % [_left])
	_check(hats.hat_of(sender) == CHOSEN_HAT and hats.face_of(sender) == CHOSEN_FACE, "the late joiner wears what its file says (%s, %d)" % [hats.hat_of(sender), hats.face_of(sender)])
	_check(ctx.service(&"kolvers").peer_ids().size() == 2, "two players are left")
	print("HOEDEN NET FAIL" if _failed else "HOEDEN NET PASS")
	# The clients go first, or they would see the host leave.
	ctx.net.send_to(sender, &"hoedennet:done")
	for tick in 240:
		if not ctx.net.ready_peers().has(sender):
			break
		await get_tree().physics_frame
	await _ticks(10)
	get_tree().quit(1 if _failed else 0)


func _run_client() -> void:
	var hats := ctx.service(&"hats")
	var me := ctx.net.local_id()
	await _kolvers(2)
	await _ticks(10)
	var host := _other()
	_check(hats.hat_of(host) == _kind(0), "the client knows the host's hat (%s)" % hats.hat_of(host))
	_check(hats.hat_of(me) == _kind(1), "and gets the first hat that is free (%s)" % hats.hat_of(me))
	var face: int = hats.face_of(me)
	var kept := _kept()
	_check(face != 0 and face != hats.face_of(host), "with a face of its own (%d, host %d)" % [face, hats.face_of(host)])
	_check(kept.get("hat") == "" and int(kept.get("face", 0)) == face, "a player who never played keeps that face, and no hat (%s)" % [kept])

	hats.request_hat(_kind(0))
	await _ticks(30)
	_check(hats.hat_of(me) == _kind(1) and hats.hat_of(host) == _kind(0), "the hat the host wears is refused (%s, host %s)" % [hats.hat_of(me), hats.hat_of(host)])
	hats.request_hat(CHOSEN_HAT)
	await _ticks(30)
	_check(hats.hat_of(me) == CHOSEN_HAT and _worn_by(_kind(1)) == 0, "a free hat is given, and the old one is free (%s)" % hats.hat_of(me))
	hats.request_face(CHOSEN_FACE)
	await _ticks(30)
	_check(hats.face_of(me) == CHOSEN_FACE and hats.hat_of(me) == CHOSEN_HAT, "another face is given, the hat stays on (%d, %s)" % [hats.face_of(me), hats.hat_of(me)])
	_check(_worn_on(me) == CHOSEN_HAT and _face_on(me) == CHOSEN_FACE, "the client's own doll wears them (%s, %d)" % [_worn_on(me), _face_on(me)])
	_check(_worn_on(host) == _kind(0) and _face_on(host) == hats.face_of(host), "the host's doll wears the host's (%s, %d)" % [_worn_on(host), _face_on(host)])
	_check(_growth_on(host) == HOST_GROWTH and _growth_on(me) == BLANK_GROWTH, "each doll shows what its player took (host %s, client %s)" % [_growth_on(host), _growth_on(me)])
	kept = _kept()
	_check(kept.get("hat") == CHOSEN_HAT and int(kept.get("face", 0)) == CHOSEN_FACE, "what the client chose is in its file (%s)" % [kept])
	_report()


func _run_late() -> void:
	var hats := ctx.service(&"hats")
	var me := ctx.net.local_id()
	await _kolvers(2)
	await _ticks(30)
	var host := _other()
	_check(ctx.service(&"kolvers").peer_ids().size() == 2, "the late joiner sees the host and itself")
	_check(hats.hat_of(me) == CHOSEN_HAT and hats.face_of(me) == CHOSEN_FACE, "a player who chose before gets that hat and face again (%s, %d)" % [hats.hat_of(me), hats.face_of(me)])
	_check(_worn_on(me) == CHOSEN_HAT and _face_on(me) == CHOSEN_FACE, "and its doll wears them (%s, %d)" % [_worn_on(me), _face_on(me)])
	_check(_worn_on(host) == _kind(0) and _growth_on(host) == HOST_GROWTH, "the host's doll wears the host's hat and shows what it took (%s, %s)" % [_worn_on(host), _growth_on(host)])
	_report()


func _report() -> void:
	var summary := _summary()
	if _failed:
		summary += " (%s saw a problem)" % _role
	print("[hoedennet] %s reports: %s" % [_role, summary])
	ctx.net.send_to_host(&"hoedennet:report", summary)


func _on_done(_sender: int, _data: Variant) -> void:
	get_tree().quit(1 if _failed else 0)


## Everything the peers should agree on, for every peer with a kolver: the
## hat and face it has, and what its doll shows here.
func _summary() -> String:
	var hats := ctx.service(&"hats")
	var ids: Array = ctx.service(&"kolvers").peer_ids()
	ids.sort()
	var parts: Array[String] = []
	for peer_id: int in ids:
		parts.append("%d %s/%d pop %s/%d G%s" % [peer_id, hats.hat_of(peer_id), hats.face_of(peer_id), _worn_on(peer_id), _face_on(peer_id), _growth_on(peer_id)])
	var free: Array[String] = []
	for kind: Dictionary in hats.kinds():
		if int(kind["worn_by"]) == 0:
			free.append(kind["id"])
	parts.append("vrij %s" % ",".join(free))
	return " | ".join(parts)


func _figure(peer_id: int) -> Node:
	var kolver := (ctx.service(&"kolvers") as Node).get_node_or_null("Kolver%d" % peer_id)
	return kolver.get_node_or_null(FIGURE) if kolver != null else null


func _look(peer_id: int) -> Dictionary:
	var figure := _figure(peer_id)
	return figure.call(&"look") if figure != null and figure.has_method(&"look") else {}


## The id of the hat that peer's doll wears here, from the model it is made
## of, or "".
func _worn_on(peer_id: int) -> String:
	var hat := _look(peer_id).get("hat") as Node
	return hat.scene_file_path.get_file().get_basename().trim_prefix("hoed_") if hat != null else ""


func _face_on(peer_id: int) -> int:
	return int(_look(peer_id).get("face", 0))


## How far that peer's doll has grown here: how many nodes, whether it wears
## the apron, how thick its arms are.
func _growth_on(peer_id: int) -> String:
	var look := _look(peer_id)
	return "%d %s %.2f" % [int(look.get("taken", -1)), "Schort" if (look.get("parts", []) as Array).has("Schort") else "-",
			float((look.get("accent", {}) as Dictionary).get("BovenL", 0.0))]


func _worn_by(hat: String) -> int:
	for kind: Dictionary in ctx.service(&"hats").kinds():
		if kind["id"] == hat:
			return int(kind["worn_by"])
	return -1


func _kind(index: int) -> String:
	return str(ctx.service(&"hats").kinds()[index]["id"])


func _other() -> int:
	for peer_id: int in ctx.service(&"kolvers").peer_ids():
		if peer_id != ctx.net.local_id():
			return peer_id
	return 0


## What this peer's file of hats holds now.
func _kept() -> Dictionary:
	var path := str(Args.list(ctx.args, "hoeden-bestand").back())
	var read: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	return read if read is Dictionary else {}


func _check(ok: bool, what: String) -> void:
	print("[hoedennet] %s %s: %s" % ["ok  " if ok else "FAIL", _role, what])
	if not ok:
		_failed = true


func _kolvers(count: int) -> void:
	var kolvers := ctx.service(&"kolvers")
	while kolvers.local_kolver() == null or kolvers.kolver_count() < count:
		await get_tree().physics_frame


func _ticks(count: int) -> void:
	for tick in count:
		await get_tree().physics_frame
