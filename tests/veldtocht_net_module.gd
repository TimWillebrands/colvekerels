extends "res://core/module.gd"
## The campaign over the network, run by tests/veldtocht_net.slarp: a client
## chooses a class and asks for a chapter, a third peer joins while the
## countdown runs, the host wins the chapter and everyone is brought back.
## Every peer writes down what it sees of the campaign at the same moments;
## the host compares. Before it asks, the client also says what only the host
## may say (a chapter won, a journey to a locked chapter) and asks for a
## chapter that is none: the host must hear none of it, or the peers no longer
## see the same.
##
##   --veldtocht-net=host|client|late

const Test := preload("res://tests/veldtocht_module.gd")

var _role := ""
var _elapsed := 0
var _legs: Dictionary
var _reports: Dictionary
var _mobs: Node


func _module_setup() -> void:
	_role = str(ctx.args.get("veldtocht-net", ""))
	_legs = ctx.session.get_or_add("toets", {"count": 0, "reports": {}})
	_legs["count"] += 1
	_reports = _legs["reports"]
	ctx.net.on_event(&"vnet:look", func(_sender: int, data: Variant) -> void: _look(str(data)))
	ctx.net.on_event(&"vnet:saw", _host_on_saw)
	ctx.net.on_event(&"vnet:done", _on_done)
	_mobs = Test.StandIn.new()
	_mobs.set(&"ctx", ctx)
	add_child(_mobs)
	ctx.provide(&"mobs", _mobs)


func _physics_process(_delta: float) -> void:
	_elapsed += 1
	var campaign := ctx.service(&"campaign")
	if _role == "client" and _legs["count"] == 1:
		if _elapsed == 20:
			ctx.service(&"classes").request_class("bouwkundige")
		elif _elapsed == 30:
			ctx.net.send_to_host(&"veldtocht:progress", {"twee": {"lives": 99, "max": 99}})
			ctx.net.send_to_host(&"veldtocht:countdown", ["twee", 0.0, 0.0, "won"])
			ctx.net.send_to_host(&"veldtocht:denied", ["een", "Dit zei de waard niet."])
			ctx.net.send_to_host(&"veldtocht:ask", ["start", "bestaat-niet"])
		elif _elapsed == 60:
			campaign.request_start("een")
	if not ctx.net.is_host():
		return
	var everyone := ctx.net.ready_peers().size() == 3
	match int(_legs["count"]):
		1:
			if everyone and not _legs.has("hub"):
				_legs["hub"] = true
				ctx.net.broadcast(&"vnet:look", "countdown")
		2:
			if everyone and not _legs.has("chapter"):
				_legs["chapter"] = _elapsed
			elif _legs.has("chapter") and _elapsed == int(_legs["chapter"]) + 30:
				ctx.net.broadcast(&"vnet:look", "chapter")
				ctx.service(&"waves").request_next()
			elif campaign.countdown().get("why", "") == "won" and not _legs.has("won"):
				_legs["won"] = true
				ctx.net.broadcast(&"vnet:look", "won")
		3:
			if everyone and not _legs.has("home"):
				_legs["home"] = _elapsed
			elif _legs.has("home") and _elapsed == int(_legs["home"]) + 30:
				ctx.net.broadcast(&"vnet:look", "home")


func _look(moment: String) -> void:
	var campaign := ctx.service(&"campaign")
	var classes := ctx.service(&"classes")
	var peers: Array = ctx.service(&"kolvers").peer_ids()
	peers.sort()
	var signs: Array = ctx.service(&"arena").markers(&"tochtpoort").map(func(gate: Node) -> String:
		return "%s:%s" % [gate.get(&"chapter"), gate.is_open()])
	var going: Dictionary = campaign.countdown()
	var saw := "%s to=%s why=%s story=%s chapters=%s signs=%s classes=%s" % [
		"hub" if campaign.in_hub() else campaign.current()["id"], going.get("to", "-"), going.get("why", "-"),
		campaign.story()["kind"], campaign.chapters(), signs,
		peers.map(func(peer: int) -> String: return classes.class_of(peer))]
	ctx.net.send_to_host(&"vnet:saw", [_role, moment, saw])


func _host_on_saw(_sender: int, data: Variant) -> void:
	var moment: String = data[1]
	(_reports.get_or_add(moment, {}) as Dictionary)[data[0]] = data[2]
	var three: Dictionary = _reports[moment]
	if three.size() < 3:
		return
	var same: bool = three["host"] == three["client"] and three["host"] == three["late"]
	print("[vnet] %s %s: %s" % ["ok  " if same else "FAIL", moment, three["host"] if same else three])
	_legs["failed"] = _legs.get("failed", false) or not same
	if moment != "home":
		return
	var countdown: String = _reports["countdown"]["host"]
	var good: bool = not _legs["failed"] and countdown.begins_with("hub to=een why=gate") \
			and str(_reports["chapter"]["host"]).begins_with("een to=- why=- story=intro") \
			and str(_reports["won"]["host"]).begins_with("een to= why=won story=won") \
			and str(three["host"]).begins_with("hub to=-") and "bouwkundige" in str(three["host"])
	print("VELDTOCHT NET %s" % ("PASS" if good else "FAIL"))
	ctx.net.broadcast(&"vnet:done", good)


func _on_done(_sender: int, good: Variant) -> void:
	# The clients go first, or they would see the host leave.
	while ctx.net.is_host() and ctx.net.ready_peers().size() > 1:
		await get_tree().physics_frame
	get_tree().quit(0 if good else 1)
