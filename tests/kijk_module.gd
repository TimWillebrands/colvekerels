extends "res://core/module.gd"
## Prints what this peer sees of a match every few seconds, to compare a host
## with its clients by eye or with a script (tests/spel_net.slarp):
##
##   --with=kijk:res://tests/kijk_module.gd [--kijk-elke=5] [--kijk-ambacht=bouwkundige]
##
## One line per look, at the same tick of the host on every peer: KIJK t=<host seconds> wave=...
## phase=... lives=... coins=... towers=... spirits=... kolvers=... A client
## may pick a class with --kijk-ambacht, to see that it reaches everyone.

var _every := 5
var _last := 0  # the last look, in host seconds
var _ask_wait := 0.0


func _module_setup() -> void:
	_every = maxi(int(str(ctx.args.get("kijk-elke", "5"))), 1)
	_last = _look_second()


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
	# Every peer looks at the same tick of the host, so the lines compare.
	var now := _look_second()
	if now <= _last:
		return
	_last = now
	var waves := ctx.service(&"waves")
	var treasury := ctx.service(&"treasury")
	var towers := ctx.service(&"towers")
	var mobs := ctx.service(&"mobs")
	var who: Array = []
	if kolvers != null and classes != null:
		var peers: Array[int] = kolvers.peer_ids()
		peers.sort()
		for peer in peers:
			who.append("%d:%s" % [peer, str(classes.class_of(peer))])
	print("KIJK t=%d wave=%s phase=%s lives=%s coins=%s towers=%s spirits=%s kolvers=%s" % [
		now,
		str(waves.wave()) if waves != null else "?",
		str(waves.phase()) if waves != null else "?",
		str(waves.lives()) if waves != null else "?",
		str(treasury.coins()) if treasury != null else "?",
		str(towers.count()) if towers != null else "?",
		str(mobs.alive_count()) if mobs != null and mobs.has_method("alive_count") else "?",
		",".join(who)])


## The second of the host this peer last passed a look at. What a client makes of the
## host's tick is a hair off a whole number; cut off instead of rounded, it would look a
## tick later than the host.
func _look_second() -> int:
	return roundi(ctx.net.host_tick()) / Engine.physics_ticks_per_second / _every * _every
