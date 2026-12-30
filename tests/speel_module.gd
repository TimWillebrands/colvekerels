extends "res://core/module.gd"
## A bot that plays a whole match of the cheese market, to see that the
## systems hold together and how the numbers work out:
##
##   godot --headless --path . -- --solo --ruleset=res://tests/oefenspel.tscn --with=speel:res://tests/speel_module.gd
##
##   --speel-ambacht=mepper|bouwkundige|hardrijder|ratelaar   the class it picks (default mepper)
##   --speel-slaan=0                 never strikes a ball
##   --speel-torens=0                never builds
##   --speel-aanwas=0                never spends points; otherwise it walks the
##                                   web toward the big nodes of its class
##   --speel-tempo=N                 makes every tick N times as long (default 1). Quicker,
##                                   but coarse: at 8 a drive moves 8 m a tick, so judge the
##                                   balance at 1. Headless a match takes about half a minute.
##   --speel-golven=N                stops after N waves (default: all)
##   --speel-torens-max=N            builds at most N towers
##   --speel-raak=F                  share of its strokes that are aimed well (default 0.6)
##   --speel-ritme=SECONDS           seconds between its strokes at least (default 0.9,
##                                   a full wind-up); it waits for the cooldown anyway
##   --speel-rapen=SECONDS           goes to a coin on the road every so many seconds (default 0: never)
##   --speel-geduld=SECONDS          gives up as stuck after so much play (default 900);
##                                   a longer level played by towers alone needs more
##   --speel-foto=DIR --speel-foto-op=30,90   saves pictures at those seconds of play (needs a window)
##
## It knows the other modules only through their services. Prints one SPEEL
## line per wave and SPEEL RESULT at the end; exits 0 when the match ended
## (won or lost) without script errors, 1 when it got stuck.

const THINK_SECONDS := 0.2
## Metres down the road from the first spirit where it stands to strike.
const STAND_AHEAD := 22.0
## It leaves spirits farther than this alone.
const REACH := 45.0

class BotBrain extends RefCounted:
	var yaw := 0.0
	var pitch := 0.0

	func look(_relative: Vector2) -> void:
		pass

	func sample() -> Dictionary:
		return {"move": Vector2.ZERO, "jump": false, "crouch": false, "sprint": false}


var _brain := BotBrain.new()
var _strikes := true
var _builds := true
var _spends := true
var _class := "mepper"
var _max_waves := 0
var _max_towers := 999
var _skill := 0.6
var _patience := 900.0
var _rhythm := 0.9
var _collect_every := 0.0
var _collect_wait := 0.0
var _photo_dir := ""
var _photo_times: Array[float] = []
var _thinking := 0.0
var _clock := 0.0
var _strike_wait := 0.0
var _holding := false  # keeps the button of the ratelslag down
var _wave_seen := 0
var _phase_seen := &""
var _done := false
var _lives_at_wave := 0
var _stats := {"hits": 0, "kills": 0, "leaks": 0, "built": 0, "strikes": {}, "picked": 0, "damage_ball": 0.0, "damage_impact": 0.0, "damage_tower": 0.0}
var _wave_stats := {}
var _kinds := {}  # spirit id -> kind
var _bad_spots: Array[Vector3] = []  # spots that turned out not to take a tower


func _module_setup() -> void:
	_strikes = str(ctx.args.get("speel-slaan", "1")) != "0"
	_builds = str(ctx.args.get("speel-torens", "1")) != "0"
	_spends = str(ctx.args.get("speel-aanwas", "1")) != "0"
	_class = str(ctx.args.get("speel-ambacht", "mepper"))
	_max_waves = int(str(ctx.args.get("speel-golven", "0")))
	_max_towers = int(str(ctx.args.get("speel-torens-max", "999")))
	_skill = float(str(ctx.args.get("speel-raak", "0.6")))
	_rhythm = float(str(ctx.args.get("speel-ritme", "0.9")))
	_collect_every = float(str(ctx.args.get("speel-rapen", "0")))
	_patience = float(str(ctx.args.get("speel-geduld", "900")))
	_photo_dir = str(ctx.args.get("speel-foto", ""))
	for moment in str(ctx.args.get("speel-foto-op", "")).split(",", false):
		_photo_times.append(float(moment))
	Engine.time_scale = float(str(ctx.args.get("speel-tempo", "1")))
	ctx.bus.on(&"mob.hit", _on_hit)
	ctx.bus.on(&"mob.spawned", func(data: Dictionary) -> void: _kinds[int(data["id"])] = str(data["kind"]))
	ctx.bus.on(&"mob.died", _on_died)
	ctx.bus.on(&"mob.leaked", _on_leaked)
	ctx.bus.on(&"tower.built", _on_built)
	ctx.bus.on(&"treasury.picked", _on_picked)
	ctx.bus.on(&"waves.phase", _on_phase)


func _module_start() -> void:
	var kolvers := ctx.service(&"kolvers")
	if kolvers != null:
		kolvers.set_local_brain(_brain)


func _physics_process(delta: float) -> void:
	if ctx == null or _done:
		return
	_clock += delta
	_strike_wait -= delta
	_collect_wait -= delta
	_thinking += delta
	if _holding:
		_rattle()
	if _photo_dir != "" and not _photo_times.is_empty() and _clock >= _photo_times[0]:
		_photo(_photo_times.pop_front())
	if _clock > _patience:
		_finish(false, "stuck: no end after %d s of play" % int(_patience))
		return
	if _thinking < THINK_SECONDS:
		return
	_thinking = 0.0
	_think()


func _think() -> void:
	var waves := ctx.service(&"waves")
	var kolvers := ctx.service(&"kolvers")
	if waves == null or kolvers == null or kolvers.local_kolver() == null:
		return
	var phase: StringName = waves.phase()
	if phase == &"gewonnen" or phase == &"verloren":
		_finish(true, String(phase))
		return
	if _max_waves > 0 and int(waves.wave()) > _max_waves:
		_finish(true, "stopped after %d waves" % _max_waves)
		return
	# One of its balls may roll through a gate. It has a match to end first.
	var campaign := ctx.service(&"campaign")
	if campaign != null and not campaign.countdown().is_empty():
		campaign.request_cancel()
	_pick_class()
	if _spends:
		_spend()
	if phase == &"wacht" or phase == &"eb":
		if _builds and _build_one():
			return
		waves.request_next()
	elif phase == &"vloed":
		if _builds:
			_build_one()
		if _collect_every > 0.0 and _collect_wait <= 0.0 and _collect():
			_collect_wait = _collect_every
			return
		if _strikes:
			_fight()


func _pick_class() -> void:
	var classes := ctx.service(&"classes")
	if classes == null or str(classes.class_of(ctx.net.local_id())) != "":
		return
	classes.request_class(_class)


func _spend() -> void:
	var progress := ctx.service(&"progress")
	if progress == null:
		return
	var me := ctx.net.local_id()
	if int(progress.points(me)) > 0:
		var next := _next_web_node(progress.web_nodes(me))
		if next != "":
			progress.request_web_node(next)
			return
	if int(progress.team_points()) > 0:
		for node: Dictionary in progress.team_nodes():
			if bool(node.get("available", false)) and not bool(node.get("bought", false)) \
					and int(node.get("cost", 99)) <= int(progress.team_points()):
				progress.request_team_node(str(node.get("id", "")))
				return


## The node to take next on the way to the best node for its class: the
## closest "groot" node that grants a key of its class's kind (slag for a
## Mepper, bouw for a Bouwkundige, loop for a Hardrijder), else any node that does,
## else the first it can take at all. "" when nothing can be taken.
func _next_web_node(web: Array) -> String:
	var prefix: String = {"mepper": "slag.", "bouwkundige": "bouw.", "hardrijder": "loop."}.get(_class, "slag.")
	var aanwas: Node = get_parent().get_node_or_null(^"aanwas")
	var grants := {}  # id -> mods, read from the module's resource
	if aanwas != null and aanwas.get(&"web") != null:
		for knoop: Resource in aanwas.get(&"web").get(&"nodes"):
			grants[knoop.get(&"id")] = knoop.get(&"mods")
	var links := {}
	var held: Array = []
	var by_id := {}
	for node: Dictionary in web:
		by_id[node["id"]] = node
		if node["taken"]:
			held.append(node["id"])
		for other: String in node["links"]:
			links[node["id"]] = links.get(node["id"], []) + [other]
			links[other] = links.get(other, []) + [node["id"]]
	if held.is_empty():
		return ""
	# Breadth first from everything held, never through a start.
	var came := {}
	var todo: Array = []
	for id: String in held:
		came[id] = ""
		todo.append(id)
	var order: Array = []
	while not todo.is_empty():
		var here: String = todo.pop_front()
		order.append(here)
		for other: String in links.get(here, []):
			if not came.has(other) and by_id.has(other) and by_id[other]["size"] != "start":
				came[other] = here
				todo.append(other)
	var suits := func(id: String) -> bool:
		return (grants.get(id, {}) as Dictionary).keys().any(func(key: String) -> bool: return key.begins_with(prefix))
	for wanted: Callable in [
			func(id: String) -> bool: return by_id[id]["size"] == "groot" and suits.call(id),
			suits,
			func(_id: String) -> bool: return true]:
		for id: String in order:
			if held.has(id) or not wanted.call(id):
				continue
			var step := id
			while not held.has(came[step]):
				step = came[step]
			if by_id[step]["available"]:
				return step
	return ""


## Goes and stands on the dearest coin lying on the road. Returns true when there was one.
func _collect() -> bool:
	var treasury := ctx.service(&"treasury")
	var kolvers := ctx.service(&"kolvers")
	if treasury == null or not treasury.has_method("pickups"):
		return false
	var best: Dictionary = {}
	for coin: Dictionary in treasury.pickups():
		if best.is_empty() or int(coin.get("amount", 0)) > int(best.get("amount", 0)):
			best = coin
	if best.is_empty():
		return false
	var at: Vector3 = best["pos"]
	var kolver: Node3D = kolvers.local_kolver()
	if kolver.has_method("teleport"):
		kolver.call("teleport", Transform3D(kolver.basis, at + Vector3.UP * 0.2))
	else:
		kolver.global_position = at + Vector3.UP * 0.2
	return true


## Builds the dearest tower it can pay for at the best free spot by the road.
## Returns true when it asked for one.
func _build_one() -> bool:
	var towers := ctx.service(&"towers")
	var treasury := ctx.service(&"treasury")
	var kolvers := ctx.service(&"kolvers")
	if towers == null or treasury == null:
		return false
	var coins := int(treasury.coins())
	var best: Dictionary = {}
	for kind: Dictionary in towers.kinds():
		if not bool(kind.get("unlocked", false)) or int(kind.get("cost", 99999)) > coins:
			continue
		if best.is_empty() or int(kind["cost"]) > int(best["cost"]):
			best = kind
	if best.is_empty() or int(towers.count()) >= _max_towers:
		return false
	# Keep a mix: no more windmills than a third of what stands.
	var standing: Array = towers.ids()
	var mills := 0
	for id: int in standing:
		if str((towers.info(id) as Dictionary).get("kind", "")) == "windmolen":
			mills += 1
	if str(best["id"]) == "windmolen" and mills * 3 > standing.size():
		for kind: Dictionary in towers.kinds():
			if str(kind["id"]) == "pijltoren" and int(kind["cost"]) <= coins:
				best = kind
	var spot: Variant = _best_spot(str(best["id"]), float(best.get("range", 10.0)))
	if spot == null:
		return false
	var at: Vector3 = spot
	# A tower is placed from nearby, so go and stand beside the spot first.
	var kolver: Node3D = kolvers.local_kolver()
	if kolver.has_method("teleport"):
		kolver.call("teleport", Transform3D(kolver.basis, at + Vector3(2.5, 0.3, 0.0)))
	else:
		kolver.global_position = at + Vector3(2.5, 0.3, 0.0)
	if not bool((towers.can_place(str(best["id"]), at) as Dictionary).get("ok", false)):
		_bad_spots.append(at)
		return true
	towers.request_build(str(best["id"]), at, 0.0)
	return true


## The free spot beside the road from which the most road is in range,
## counting the stretch near the market double.
func _best_spot(kind: String, reach: float) -> Variant:
	var towers := ctx.service(&"towers")
	var arena := ctx.service(&"arena")
	if arena == null:
		return null
	var best: Variant = null
	var best_score := 0.0
	for pad: Node in arena.markers(&"pad"):
		var total: float = pad.length()
		var samples: Array[Vector3] = []
		var distance := 0.0
		while distance <= total:
			samples.append(pad.point_at(distance))
			distance += 3.0
		distance = 6.0
		while distance < total - 4.0:
			for side: float in [-1.0, 1.0]:
				for away: float in [3.5, 6.0]:
					var at: Vector3 = pad.point_at(distance) + pad.side_at(distance) * side * (float(pad.width) * 0.5 + away)
					at.y = 0.0
					# Too far from where the bot stands now is fine: it goes there.
					var verdict: Dictionary = towers.can_place(kind, at)
					if not bool(verdict.get("ok", false)) and str(verdict.get("reason", "")) != "Te ver weg":
						continue
					if _bad_spots.has(at):
						continue
					var score := 0.0
					for index in samples.size():
						if Vector2(samples[index].x - at.x, samples[index].z - at.z).length() <= reach:
							score += 1.0 + float(index) / float(samples.size())
					if score > best_score:
						best_score = score
						best = at
			distance += 4.0
	return best


## Stands on the road ahead of the first spirit and chooses a stroke: the boog
## at a crowd, the drijf at a tough one or a loner, the rol at a file.
func _fight() -> void:
	var mobs := ctx.service(&"mobs")
	var stroke := ctx.service(&"stroke")
	var arena := ctx.service(&"arena")
	var kolvers := ctx.service(&"kolvers")
	if mobs == null or stroke == null or arena == null:
		return
	var pads: Array = arena.markers(&"pad")
	if pads.is_empty():
		return
	var pad: Node = pads[0]
	var first := -1
	var furthest := -1.0
	for id: int in mobs.ids():
		var along := float(mobs.progress_of(id))
		if along > furthest:
			furthest = along
			first = id
	if first < 0:
		_holding = false
		return
	var stand_at := minf(furthest + STAND_AHEAD, float(pad.length()) - 2.0)
	var stand: Vector3 = pad.point_at(stand_at) + Vector3.UP * 0.1
	var kolver: Node3D = kolvers.local_kolver()
	if kolver.global_position.distance_to(stand) > 5.0:
		if kolver.has_method("teleport"):
			kolver.call("teleport", Transform3D(kolver.basis, stand))
		else:
			kolver.global_position = stand
		return
	var rattles: bool = "ratel" in stroke.kind_ids()
	if not rattles and (_strike_wait > 0.0 or float(stroke.cooldown()["left"]) > 0.0):
		return
	var here := kolver.global_position
	var crowd := -1
	var crowd_size := 0
	var toughest := first
	for id: int in mobs.ids():
		var at: Vector3 = mobs.position_of(id)
		if at.distance_to(here) > REACH or at.distance_to(here) < 6.0:
			continue
		var near: int = mobs.in_range(at, 3.5).size()
		if near > crowd_size:
			crowd_size = near
			crowd = id
		if float(mobs.hp_of(id)) > float(mobs.hp_of(toughest)):
			toughest = id
	var kind := "drijf"
	var target := toughest
	if rattles:
		# Holds the button on whoever is nearest the cheese.
		kind = "ratel"
		target = first
	elif crowd_size >= 4:
		kind = "boog"
		target = crowd
	elif crowd_size >= 2 and float(mobs.hp_of(toughest)) < 200.0:
		kind = "rol"
		target = first
	# Where it will be when the ball gets there.
	var pace: float = {"drijf": 55.0, "boog": 13.0, "rol": 18.0, "ratel": 38.0}[kind]
	var at: Vector3 = mobs.position_of(target)
	var seconds := Vector2(at.x - here.x, at.z - here.z).length() / pace
	var info: Dictionary = mobs.info(_kind_of(mobs, target))
	var ahead: float = float(info.get("speed", 2.6)) * seconds
	at += pad.forward_at(mobs.progress_of(target)) * ahead
	var aimed_well: bool = ctx.chance.randf() < _skill
	var offset := at - here
	var flat := Vector2(offset.x, offset.z).length()
	_brain.yaw = atan2(-offset.x, -offset.z) + (0.0 if aimed_well else ctx.chance.randf_range(-0.12, 0.12))
	_brain.pitch = 0.0 if aimed_well else ctx.chance.randf_range(-0.05, 0.1)
	var power := 1.0
	if kind == "drijf":
		# The drive leaves 5.5 degrees above where it looks, from 0.3 m up.
		var flight := flat / (62.0 * _drive_bonus())
		_brain.pitch += atan2(offset.y - 0.3 + 4.9 * flight * flight, maxf(flat, 0.5)) - deg_to_rad(5.5)
	elif kind == "ratel":
		var flight := flat / 38.0
		_brain.pitch += atan2(offset.y - 0.3 + 4.9 * flight * flight, maxf(flat, 0.5)) - deg_to_rad(3.0)
	elif kind == "boog":
		power = _power_for(stroke, here, flat)
	if rattles:
		_holding = flat <= REACH
		return
	_strike_wait = _rhythm
	# The view follows the brain on the next tick; it aims along the view.
	await get_tree().physics_frame
	await get_tree().physics_frame
	if stroke.request_strike(kind, power):
		_stats["strikes"][kind] = int(_stats["strikes"].get(kind, 0)) + 1


## The next ball of a held ratelslag, along the aim of the last thought.
func _rattle() -> void:
	var stroke := ctx.service(&"stroke")
	if float(stroke.cooldown()["left"]) <= 0.0 and stroke.request_strike("ratel", 1.0):
		_stats["strikes"]["ratel"] = int(_stats["strikes"].get("ratel", 0)) + 1


## The bot learns each spirit's kind from the bus, as a player sees it.
func _kind_of(_mobs: Object, id: int) -> String:
	return str(_kinds.get(id, "kaasdief"))


func _drive_bonus() -> float:
	var mods := ctx.service(&"mods")
	if mods == null:
		return 1.0
	var me := ctx.net.local_id()
	return 1.0 + float(mods.total(me, &"slag.kracht")) + float(mods.total(me, &"slag.vol"))


## The wind-up with which a boogslag comes down this far away, by halving,
## with the stroke's own preview.
func _power_for(stroke: Object, here: Vector3, flat: float) -> float:
	var low := 0.05
	var high := 0.97
	for step in 7:
		var middle := (low + high) * 0.5
		var landing: Variant = stroke.predict("boog", middle)["landing"]
		if landing is Vector3 and Vector2(landing.x - here.x, landing.z - here.z).length() < flat:
			low = middle
		else:
			high = middle
	return high


func _photo(moment: float) -> void:
	if ctx.headless:
		return
	await RenderingServer.frame_post_draw
	var path := "%s/speel_%03d.png" % [_photo_dir, int(moment)]
	print("SPEEL photo %s: %s" % [path, error_string(get_viewport().get_texture().get_image().save_png(path))])


func _on_hit(data: Dictionary) -> void:
	_stats["hits"] += 1
	var source := String(data.get("source", &""))
	if source == "bal":
		_stats["damage_ball"] += float(data.get("amount", 0.0))
	elif source == "slag.inslag":
		_stats["damage_impact"] += float(data.get("amount", 0.0))
	else:
		_stats["damage_tower"] += float(data.get("amount", 0.0))


func _on_died(_data: Dictionary) -> void:
	_stats["kills"] += 1
	_wave_stats["kills"] = int(_wave_stats.get("kills", 0)) + 1


func _on_leaked(_data: Dictionary) -> void:
	_stats["leaks"] += 1
	_wave_stats["leaks"] = int(_wave_stats.get("leaks", 0)) + 1


func _on_built(_data: Dictionary) -> void:
	_stats["built"] += 1


func _on_picked(data: Dictionary) -> void:
	_stats["picked"] += int(data.get("amount", 0))


func _on_phase(data: Dictionary) -> void:
	var phase: StringName = data.get("phase", &"")
	var wave := int(data.get("wave", 0))
	if phase == &"vloed":
		_wave_seen = wave
		_wave_stats = {"start": _clock}
	elif _phase_seen == &"vloed":
		var waves := ctx.service(&"waves")
		var treasury := ctx.service(&"treasury")
		var towers := ctx.service(&"towers")
		print("SPEEL wave %d: %.0f s, kills %d, leaks %d, lives %s, coins %s, towers %s" % [
			_wave_seen, _clock - float(_wave_stats.get("start", _clock)),
			int(_wave_stats.get("kills", 0)), int(_wave_stats.get("leaks", 0)),
			str(waves.lives()) if waves != null else "?",
			str(treasury.coins()) if treasury != null else "?",
			str(towers.count()) if towers != null else "?"])
	_phase_seen = phase


func _finish(ended: bool, how: String) -> void:
	_done = true
	var waves := ctx.service(&"waves")
	var progress := ctx.service(&"progress")
	var me := ctx.net.local_id()
	print("SPEEL RESULT %s after %.0f s: lives %s, level %s, %s" % [
		how, _clock, str(waves.lives()) if waves != null else "?",
		str(progress.level(me)) if progress != null else "?", str(_stats)])
	if progress != null and progress.has_method("web_nodes"):
		var held: Array = progress.web_nodes(me).filter(func(n: Dictionary) -> bool: return n["taken"]).map(func(n: Dictionary) -> String: return n["id"])
		print("SPEEL WEB %s" % ", ".join(held))
	var towers := ctx.service(&"towers")
	if towers != null:
		var by_kind := {}
		for id: int in towers.ids():
			var info: Dictionary = towers.info(id)
			var kind := str(info.get("kind", "?"))
			var sum: Dictionary = by_kind.get(kind, {"n": 0, "damage": 0.0, "kills": 0})
			sum["n"] += 1
			sum["damage"] += float(info.get("damage", 0.0))
			sum["kills"] += int(info.get("kills", 0))
			by_kind[kind] = sum
		print("SPEEL TOWERS %s" % str(by_kind))
	Engine.time_scale = 1.0
	get_tree().quit(0 if ended else 1)
