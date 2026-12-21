extends "res://core/module.gd"
## Prints what this peer sees of a match every few seconds, to compare a host
## with its clients by eye or with a script (tests/kaasmarkt_net.sh):
##
##   --with=kijk:res://tests/kijk_module.gd [--kijk-elke=5] [--kijk-ambacht=bouwkundige]
##
## One line per look, in the same wall-clock seconds on every peer: KIJK t=<Unix seconds> wave=...
## phase=... cheeses=... coins=... towers=... spirits=... kolvers=... A client
## may pick a class with --kijk-ambacht, to see that it reaches everyone.

var _every := 5
var _last := 0
var _ask_wait := 0.0


func _module_setup() -> void:
	_every = maxi(int(str(ctx.args.get("kijk-elke", "5"))), 1)


func _process(delta: float) -> void:
	if ctx == null:
		return
	# A class can only be changed between waves: keep asking until it holds.
	var wanted := str(ctx.args.get("kijk-ambacht", ""))
	var classes := ctx.service(&"classes")
	var kolvers := ctx.service(&"kolvers")
	_ask_wait -= delta
	if wanted != "" and _ask_wait <= 0.0 and classes != null and kolvers != null and kolvers.local_kolver() != null \
			and str(classes.class_of(ctx.net.local_id())) != wanted:
		_ask_wait = 1.0
		classes.request_class(wanted)
	# Every peer looks in the same seconds of the wall clock, so the lines compare.
	var now := int(Time.get_unix_time_from_system())
	if now == _last or now % _every != 0:
		return
	_last = now
	var waves := ctx.service(&"waves")
	var treasury := ctx.service(&"treasury")
	var towers := ctx.service(&"towers")
	var mobs := ctx.service(&"mobs")
	var who: Array = []
	if kolvers != null and classes != null:
		for peer: int in kolvers.peer_ids():
			who.append("%d:%s" % [peer, str(classes.class_of(peer))])
		who.sort()
	print("KIJK t=%d wave=%s phase=%s cheeses=%s coins=%s towers=%s spirits=%s kolvers=%s" % [
		now,
		str(waves.wave()) if waves != null else "?",
		str(waves.phase()) if waves != null else "?",
		str(waves.cheeses()) if waves != null else "?",
		str(treasury.coins()) if treasury != null else "?",
		str(towers.count()) if towers != null else "?",
		str(mobs.alive_count()) if mobs != null and mobs.has_method("alive_count") else "?",
		",".join(who)])
