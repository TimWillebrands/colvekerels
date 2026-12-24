extends "res://core/module.gd"
## Stand-ins for the services the scherm module reads, shaped as the contract
## says, and a scripted little match that walks them through every state the
## screens have, taking a screenshot of each:
##
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot --path . --resolution 1920x1080 -- --solo \
##       --ruleset=res://tests/kaasmarkt_kaal.tscn --level=res://tests/kaasmarkt_baan.tscn \
##       --with=bouwmenu:res://modules/bouwmenu/bouwmenu.tscn \
##       --with=scherm:res://modules/scherm/scherm.tscn --with=nep:res://tests/scherm_nep.gd \
##       --nep-map=/tmp/tg/scherm/shots
##
##   --nep-map=DIR     where the PNGs go (default /tmp/tg/scherm/shots)
##   --nep-alleen=a,b  only these states, by name
##   --nep-echt        keep the services real modules offer and stand in only
##                     for missing ones (to try the screens with the real game)
##
## Without --nep-echt every stand-in replaces the real service, so the script
## controls the whole match. Prints SCHERM PASS or SCHERM FAIL.
##
## Headless it plays the same match with the same checks and takes no pictures;
## leave --with=scherm out then, it brings its own (scherm_los.gd).

const Los = preload("res://tests/scherm_los.gd")

class StillBrain extends RefCounted:
	var yaw := deg_to_rad(120.0)
	var pitch := deg_to_rad(-8.0)

	func look(_relative: Vector2) -> void:
		pass

	func sample() -> Dictionary:
		return {"move": Vector2.ZERO, "jump": false}


class NepWaves extends RefCounted:
	var ctx: RefCounted
	var _phase := &"wacht"
	var _wave := 1
	var _left := 0.0
	var _cheeses := 20
	var eb_seconds := 25.0

	func phase() -> StringName:
		return _phase

	func wave() -> int:
		return _wave

	func wave_count() -> int:
		return 6

	func seconds_left() -> float:
		return _left if _phase == &"eb" else 0.0

	func preview() -> Array[Dictionary]:
		var groups: Array[Dictionary] = [{"kind": "kaasdief", "count": 4 + _wave * 2}]
		if _wave >= 2:
			groups.append({"kind": "dwaallicht", "count": 3 * _wave})
		if _wave >= 4:
			groups.append({"kind": "bullebak", "count": _wave - 3})
		return groups

	func cheeses() -> int:
		return _cheeses

	func cheeses_max() -> int:
		return 20

	func request_next() -> void:
		if _phase == &"wacht":
			set_phase(&"eb", eb_seconds)
		elif _phase == &"eb":
			set_phase(&"vloed")

	func request_restart() -> void:
		ctx.bus.emit(&"match.reset", {})
		_wave = 1
		_cheeses = 20
		set_phase(&"wacht")

	func set_phase(next: StringName, seconds := 0.0) -> void:
		_phase = next
		_left = seconds
		ctx.bus.emit(&"waves.phase", {"phase": next, "wave": _wave, "of": 6, "seconds": seconds})

	func steal(count: int) -> void:
		_cheeses = maxi(0, _cheeses - count)
		ctx.bus.emit(&"waves.cheese", {"left": _cheeses, "max": 20, "lost": count, "pos": Vector3.ZERO})

	func clear(flawless: bool) -> void:
		ctx.bus.emit(&"waves.cleared", {"wave": _wave, "of": 6, "flawless": flawless})
		_wave += 1
		set_phase(&"eb", eb_seconds)

	func tick(delta: float) -> void:
		if _phase == &"eb":
			_left = maxf(0.0, _left - delta)


class NepTreasury extends RefCounted:
	var ctx: RefCounted
	var _coins := 150

	func coins() -> int:
		return _coins

	func add(amount: int, reason: StringName = &"", _pos: Variant = null) -> void:
		_coins += amount
		ctx.bus.emit(&"treasury.changed", {"coins": _coins, "delta": amount, "reason": reason})

	func spend(amount: int) -> bool:
		if amount > _coins:
			return false
		add(-amount, &"bouw")
		return true

	func drop(_pos: Vector3, _amount: int) -> void:
		pass


class NepTowers extends RefCounted:
	var ctx: RefCounted
	var _selected := ""
	var _ids: Array[int] = []

	func kinds() -> Array[Dictionary]:
		var progress: Object = ctx.service(&"progress")
		var discount := 0.0
		var mods: Object = ctx.service(&"mods")
		if mods != null:
			discount = clampf(mods.total(ctx.net.local_id(), &"bouw.korting"), 0.0, 0.9)
		var list: Array[Dictionary] = []
		for entry: Array in [["pijltoren", "Pijltoren", "Snel en goedkoop. Schiet pijlen op de dichtstbijzijnde geest.", 60, 11.0],
				["windmolen", "Windmolen", "Blaast geesten terug de weg op.", 110, 9.0],
				["ijspegeltoren", "IJspegeltoren", "Traag, maar een ijspegel doet pijn en koelt af.", 150, 15.0]]:
			var unlocked: bool = progress == null or entry[0] == "pijltoren" or progress.unlocked(entry[0])
			list.append({"id": entry[0], "label": entry[1], "description": entry[2], "cost": int(entry[3] * (1.0 - discount)),
					"base_cost": entry[3], "range": entry[4], "unlocked": unlocked, "icon": entry[0]})
		return list

	func request_build(kind: String, _pos: Vector3, _yaw: float) -> void:
		ctx.bus.emit(&"tower.built", {"id": _ids.size() + 1, "kind": kind, "pos": Vector3.ZERO, "by": ctx.net.local_id()})
		_ids.append(_ids.size() + 1)

	func request_sell(_id: int) -> void:
		pass

	func can_place(_kind: String, _pos: Vector3) -> Dictionary:
		return {"ok": true, "reason": ""}

	func select(kind: String) -> void:
		_selected = kind
		ctx.bus.emit(&"towers.mode", {"kind": kind})

	func selected() -> String:
		return _selected

	func ids() -> Array[int]:
		return _ids

	func count() -> int:
		return _ids.size()

	func info(id: int) -> Dictionary:
		return {"id": id, "kind": "pijltoren", "pos": Vector3.ZERO, "by": 1, "ready": true, "kills": 0, "damage": 0.0}


## Two pieces, for the hand panel: one to turn and fit, one too dear.
class NepStructures extends RefCounted:
	var ctx: RefCounted
	var _selected := ""

	func kinds() -> Array[Dictionary]:
		return [
			{"id": "vlonder", "label": "Vlonder", "description": "Een vlonder om over te lopen.", "category": &"basis",
				"cost": 5, "unlocked": true, "icon": "vlonder"},
			{"id": "glijbaan", "label": "Glijbaan", "description": "Een baan om van af te surfen.", "category": &"glijbanen",
				"cost": 900, "unlocked": true, "icon": "glijbaan"},
		]

	func select(kind: String) -> void:
		_selected = kind
		ctx.bus.emit(&"structures.mode", {"kind": kind})

	func selected() -> String:
		return _selected


class NepClasses extends RefCounted:
	var ctx: RefCounted
	var _chosen: Dictionary = {}

	func kinds() -> Array[Dictionary]:
		return [
			{"id": "mepper", "label": "Mepper", "motto": "Eén mep zegt genoeg.",
				"description": "Sterk in slaan. Ballen gaan harder en doen de helft meer schade; het opwinden gaat vlugger.",
				"color": Color("#b5482f"), "icon": "kolver_mepper"},
			{"id": "bouwkundige", "label": "Bouwkundige", "motto": "Wat ik bouw, dat staat.",
				"description": "Sterk in bouwen. Torens kosten een derde minder, staan twee keer zo snel en reiken verder. Slaat wat zachter.",
				"color": Color("#2f6fb5"), "icon": "kolver_bouwkundige"},
			{"id": "hardrijder", "label": "Hardrijder", "motto": "Glad is goed.",
				"description": "Sterk in lopen. Je loopt harder, springt hoger en komt vlot door het moeras. Slaat wat zachter.",
				"color": Color("#2c8978"), "icon": "kolver_hardrijder"},
		]

	func class_of(peer: int) -> String:
		return str(_chosen.get(peer, ""))

	func request_class(kind: String) -> void:
		_chosen[ctx.net.local_id()] = kind
		ctx.bus.emit(&"class.changed", {"peer": ctx.net.local_id(), "kind": kind})

	func can_change() -> bool:
		var waves: Object = ctx.service(&"waves")
		return waves == null or waves.phase() in [&"wacht", &"eb"]


class NepProgress extends RefCounted:
	var ctx: RefCounted
	var _level := 1
	var _xp := 0.3
	var _points := 0
	var _held: Dictionary = {}
	var _team := 0
	var _bought: Dictionary = {}

	## A small web: [id, label, description, position, links, size, start_for].
	const WEB: Array = [
		["klap", "Eerste klap", "Hier begint de Mepper. Ballen doen 5% meer schade.", Vector2(0, -120), [], "start", "mepper"],
		["tafel", "Tekentafel", "Hier begint de Bouwkundige. Torens kosten 5% minder.", Vector2(-104, 60), [], "start", "bouwkundige"],
		["ijs", "IJsbaan", "Hier begint de Hardrijder. Je loopt 5% harder.", Vector2(104, 60), [], "start", "hardrijder"],
		["hand", "Vaste hand", "Je ballen doen 8% meer schade.", Vector2(0, -220), ["klap"], "klein", ""],
		["moker", "Stoommoker", "Je ballen doen 30% meer schade.", Vector2(0, -320), ["hand"], "groot", ""],
		["smids", "Smidsvuur", "Je ballen vliegen 5% harder.", Vector2(-90, -150), ["klap"], "klein", ""],
		["aambeeld", "Aambeeld", "Je torens staan 10% sneller overeind.", Vector2(-130, -40), ["smids", "tafel"], "klein", ""],
		["vlijt", "Vlijt", "Je torens staan 15% sneller overeind.", Vector2(-190, 110), ["tafel"], "klein", ""],
		["meester", "Meesterhand", "Torens die jij bouwt doen 30% meer schade.", Vector2(-280, 160), ["vlijt"], "groot", ""],
		["aanloop", "Aanloop", "Je loopt 4% harder.", Vector2(90, -150), ["klap"], "klein", ""],
		["lont", "Korte lont", "Je knallen laden 8% sneller op.", Vector2(130, -40), ["aanloop", "ijs"], "klein", ""],
		["benen", "Rappe benen", "Je loopt 6% harder.", Vector2(190, 110), ["ijs"], "klein", ""],
		["elfsteden", "Elfstedenbenen", "Je loopt 20% harder.", Vector2(280, 160), ["benen"], "groot", ""],
	]
	const NODES: Array = [
		["windmolen", "Windmolen", "Vrij te bouwen: een molen die geesten terugblaast.", 1, "", "windmolen"],
		["wieken", "Stevige wieken", "Windmolens blazen 25% verder terug.", 1, "windmolen", ""],
		["ijspegeltoren", "IJspegeltoren", "Vrij te bouwen: traag, maar hard en koud.", 2, "windmolen", "ijspegeltoren"],
		["pijlpunten", "Ijzeren punten", "Alle torens doen 15% meer schade.", 2, "", ""],
	]

	func level(_peer: int) -> int:
		return _level

	func level_progress(_peer: int) -> float:
		return _xp

	func points(_peer: int) -> int:
		return _points

	func web_nodes(_peer: int) -> Array[Dictionary]:
		var kind := str(ctx.service(&"classes").class_of(ctx.net.local_id()))
		var held := _held.duplicate()
		for node: Array in WEB:
			if node[6] == kind and kind != "":
				held[node[0]] = true
		var list: Array[Dictionary] = []
		for node: Array in WEB:
			var near := false
			for other: Array in WEB:
				if held.has(other[0]) and ((node[4] as Array).has(other[0]) or (other[4] as Array).has(node[0])):
					near = true
			list.append({"id": node[0], "label": node[1], "description": node[2], "pos": node[3], "links": node[4],
					"size": node[5], "start_for": node[6], "taken": held.has(node[0]),
					"available": not held.has(node[0]) and node[5] != "start" and near and _points > 0})
		return list

	func request_web_node(id: String) -> void:
		for node: Dictionary in web_nodes(ctx.net.local_id()):
			if node["id"] == id and node["available"]:
				_points -= 1
				_held[id] = true
				ctx.bus.emit(&"progress.changed", {"peer": ctx.net.local_id()})

	func team_points() -> int:
		return _team

	func team_nodes() -> Array[Dictionary]:
		var list: Array[Dictionary] = []
		for node: Array in NODES:
			list.append({"id": node[0], "label": node[1], "description": node[2], "cost": node[3], "requires": node[4],
					"bought": _bought.has(node[0]), "available": (node[4] == "" or _bought.has(node[4])) and _team >= int(node[3]), "unlocks": node[5]})
		return list

	func request_team_node(id: String) -> void:
		for node: Dictionary in team_nodes():
			if node["id"] == id and node["available"] and not node["bought"] and _team >= int(node["cost"]):
				_team -= int(node["cost"])
				_bought[id] = true
				ctx.bus.emit(&"progress.changed", {"peer": 0})
				ctx.bus.emit(&"progress.unlocked", {"node": id, "unlocks": node["unlocks"]})

	func unlocked(id: String) -> bool:
		return id == "pijltoren" or _bought.has(id)

	func level_up() -> void:
		_level += 1
		_points += 1
		_xp = 0.1
		ctx.bus.emit(&"progress.levelup", {"peer": ctx.net.local_id(), "level": _level})
		ctx.bus.emit(&"progress.changed", {"peer": ctx.net.local_id()})

	func give_team(amount: int) -> void:
		_team += amount
		ctx.bus.emit(&"progress.changed", {"peer": 0})

	func reset() -> void:
		_level = 1
		_xp = 0.0
		_points = 0
		_team = 0
		_bought.clear()
		_held.clear()


## Four hats; peer 99, who is not there, wears the second.
class NepHats extends RefCounted:
	const OTHER := 99
	var ctx: RefCounted
	var asked: Array[String] = []  # every request_hat, granted or not
	var _hats: Dictionary = {}  # peer -> hat
	var _face := 7

	func kinds() -> Array[Dictionary]:
		var list: Array[Dictionary] = []
		for entry: Array in [["kaasbol", "Kaasbol"], ["klomp", "Klomp"], ["molen", "Molen"], ["theepot", "Theepot"]]:
			var worn_by: Variant = _hats.find_key(entry[0])
			list.append({"id": entry[0], "label": entry[1], "icon": "res://modellen/plaatjes/hoed_%s.png" % entry[0],
					"worn_by": worn_by if worn_by != null else 0})
		return list

	func hat_of(peer: int) -> String:
		return str(_hats.get(peer, ""))

	func face_of(_peer: int) -> int:
		return _face

	func request_hat(id: String) -> void:
		asked.append(id)
		if _hats.find_key(id) == null:
			wear(ctx.net.local_id(), id)

	func request_face(face: int) -> void:
		_face = face
		wear(ctx.net.local_id(), hat_of(ctx.net.local_id()))

	func wear(peer: int, id: String) -> void:
		_hats[peer] = id
		ctx.bus.emit(&"hat.changed", {"peer": peer, "hat": id, "face": _face})


## The kolvers service for the rack: remembers what the view was asked, and
## passes it on. A headless kolver has no camera to look at.
class NepView extends RefCounted:
	var real: Object
	var mirrored := false
	var zoom := 1.0

	func local_kolver() -> Object:
		return real.local_kolver()

	func position_of(peer: int) -> Variant:
		return real.position_of(peer)

	func mirror_local(on: bool) -> void:
		mirrored = on
		real.mirror_local(on)

	func set_local_zoom(times: float) -> void:
		zoom = times
		real.set_local_zoom(times)


## A hats service without a single hat.
class NoHats extends RefCounted:
	func kinds() -> Array[Dictionary]:
		return []


class NepMobs extends RefCounted:
	var alive := 0

	func kinds() -> Array[String]:
		return ["kaasdief", "dwaallicht", "bullebak"]

	func info(kind: String) -> Dictionary:
		var labels := {"kaasdief": "Kaasdief", "dwaallicht": "Dwaallicht", "bullebak": "Bullebak"}
		return {"id": kind, "label": labels.get(kind, kind), "hp": 30.0, "speed": 2.6, "reward": 5, "steals": 1, "icon": "geest_" + kind}

	func alive_count() -> int:
		return alive


## The stroke as the contract has it: the kinds with a hint, a picture for one
## of them, and a rest after a stroke that the script starts with strike().
class NepStroke extends RefCounted:
	const KINDS: Array[Dictionary] = [
		{"id": "drijf", "label": "Drijfslag", "hint": "Vlak en ver. Wie scherp mikt, raakt scherp.", "icon": null, "cooldown": 1.8},
		{"id": "boog", "label": "Boogslag", "hint": "Hoog over alles heen; ontploft waar hij neerkomt.", "icon": null, "cooldown": 3.0},
		{"id": "rol", "label": "Rolslag", "hint": "Rolt over de grond en wint onderweg aan gewicht.", "icon": null, "cooldown": 1.2},
	]
	var windup := 0.0
	var left := 0.0
	var chosen := "drijf"

	func kinds() -> Array[Dictionary]:
		return KINDS

	func charge() -> float:
		return windup

	func current_label() -> String:
		return str(_current()["label"])

	func current_kind() -> String:
		return chosen

	func select(id: String) -> bool:
		if not KINDS.any(func(kind: Dictionary) -> bool: return kind["id"] == id):
			return false
		chosen = id
		return true

	func cooldown() -> Dictionary:
		return {"left": left, "total": float(_current()["cooldown"])}

	func strike() -> void:
		left = float(_current()["cooldown"])

	func tick(delta: float) -> void:
		left = maxf(left - delta, 0.0)

	func cancel() -> void:
		windup = 0.0

	func kind_ids() -> Array:
		return ["drijf", "boog", "rol"]

	func request_strike(_kind: String, _power: float) -> void:
		pass

	func _current() -> Dictionary:
		return KINDS.filter(func(kind: Dictionary) -> bool: return kind["id"] == chosen)[0]


## A stroke module from before the contract: no kinds, no rest, no select.
class OudeStroke extends RefCounted:
	func charge() -> float:
		return 0.0

	func current_kind() -> String:
		return "drijf"

	func current_label() -> String:
		return "Drijfslag"


class NepBlast extends RefCounted:
	var left := 2.4

	func charges() -> float:
		return left

	func max_charges_of_local() -> int:
		return 3

	func request_blast() -> void:
		pass


var _los: Los  # the screens' own context, when headless
var _waves: NepWaves
var _progress: NepProgress
var _stroke: NepStroke
var _folder := ""
var _only: PackedStringArray = []
var _failed := false
var _shots := 0


func _module_setup() -> void:
	var real := ctx.args.has("nep-echt")
	_waves = NepWaves.new()
	_progress = NepProgress.new()
	_stroke = NepStroke.new()
	var stand_ins: Dictionary = {
		&"waves": _waves, &"treasury": NepTreasury.new(), &"towers": NepTowers.new(),
		&"structures": NepStructures.new(),
		&"classes": NepClasses.new(), &"progress": _progress, &"mobs": NepMobs.new(),
		&"hats": NepHats.new(),
	}
	for service_name: StringName in stand_ins:
		var stand_in: RefCounted = stand_ins[service_name]
		if &"ctx" in stand_in:
			stand_in.set(&"ctx", ctx)
		if ctx.service(service_name) == null or not real:
			ctx.provide(service_name, stand_in)
		else:
			print("[nep] using the real '%s'" % service_name)
	# The stroke and blast stand in too, so the script can show a wind-up.
	for service_name: StringName in [&"stroke", &"blast"]:
		if ctx.service(service_name) == null or not real:
			ctx.provide(service_name, _stroke if service_name == &"stroke" else NepBlast.new())
	ctx.bus.on(&"match.reset", func(_data: Dictionary) -> void: _progress.reset())


func _module_start() -> void:
	_folder = str(ctx.args.get("nep-map", "/tmp/tg/scherm/shots"))
	_only = str(ctx.args.get("nep-alleen", "")).split(",", false)
	DirAccess.make_dir_recursive_absolute(_folder)
	var kolvers: Object = ctx.service(&"kolvers")
	if kolvers != null:
		kolvers.set_local_brain(StillBrain.new())
	if ctx.headless:
		_los = Los.new(get_parent(), ctx)
	_run()


func _process(delta: float) -> void:
	if _waves != null:
		_waves.tick(delta)
	if _stroke != null:
		_stroke.tick(delta)


func _run() -> void:
	var treasury: Object = ctx.service(&"treasury")
	var towers: Object = ctx.service(&"towers")
	var mobs: Object = ctx.service(&"mobs")
	await _wait(2.0)
	_expect("the book opens by itself, to choose a start", _modal() == "Boek" and _choosing() \
			and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE)
	await _shot("01_keuze")
	_press(KEY_1)
	await _wait(0.6)
	_expect("1 takes the first start and closes the book", _modal() == "")
	_expect("class chosen", _class() == "mepper")
	_expect("then the HUD tells of the hat rack", _hud_line() == "K: kies je hoed bij de kapstok")
	await _shot("02_wacht")
	await _hand_panel(treasury, towers)
	await _story_sheet()
	await _hat_rack()

	_waves.request_next()
	treasury.add(25, &"golf")
	await _wait(0.3)
	await _shot("03_eb")

	towers.select("pijltoren")
	await _wait(0.3)
	await _shot("04_bouw")
	ctx.bus.emit(&"tower.denied", {"kind": "pijltoren", "reason": "Te dicht bij de weg."})
	await _wait(0.15)
	await _shot("05_geweigerd")
	towers.select("")
	treasury.spend(60)
	towers.request_build("pijltoren", Vector3.ZERO, 0.0)

	_waves.set_phase(&"vloed")
	if mobs is NepMobs:
		(mobs as NepMobs).alive = 9
	_stroke.windup = 0.65
	await _wait(0.5)
	await _shot("06_vloed")
	await _wait(2.6)
	_waves.steal(1)
	await _wait(0.25)
	await _shot("07_kaas_gestolen")
	_stroke.windup = 0.0
	for index in 3:
		ctx.bus.emit(&"mob.died", {"id": index, "kind": "kaasdief", "pos": Vector3.ZERO, "by": ctx.net.local_id(), "source": &"bal", "reward": 5})
		treasury.add(5, &"raap")
	await _wait(1.6)

	_waves.clear(false)
	_progress.give_team(1)
	await _wait(0.5)
	await _shot("08_golf_af")
	await _wait(2.6)
	_progress.level_up()
	await _wait(0.5)
	await _shot("09_niveau")
	await _wait(2.7)

	_press(KEY_TAB)
	await _wait(0.5)
	_expect("Tab opens the book", _modal() == "Boek" and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE)
	await _shot("10_boek")
	_progress.request_web_node("hand")
	_progress.request_team_node("windmolen")
	await _wait(0.5)
	await _shot("11_boek_gekocht")
	_press(KEY_TAB)
	await _wait(0.4)
	_expect("Tab closes the book", _modal() == "")
	await _shot("12_vrijgespeeld")
	await _wait(2.8)

	_press(KEY_C)
	await _wait(0.4)
	_expect("C opens the book to choose", _modal() == "Boek" and _choosing())
	await _shot("13_keuze_wissel")
	_press(KEY_2)
	await _wait(0.3)
	_expect("a node would be lost: 2 only asks", _modal() == "Boek" and _class() == "mepper")
	await _shot("13b_keuze_vraag")
	_press(KEY_ESCAPE)
	await _wait(0.3)
	_expect("Esc keeps the class", _modal() == "" and _class() == "mepper")

	_waves.set_phase(&"vloed")
	_press(KEY_C)
	await _wait(0.3)
	_expect("C does not open the book during the flood", _modal() == "")
	await _shot("14_geen_wissel")
	_waves.steal(18)
	_waves.set_phase(&"verloren")
	await _wait(1.6)
	_expect("losing opens the end screen", _modal() == "Einde")
	_press(KEY_K)
	await _wait(0.3)
	_expect("K does not open the hat rack over it", _modal() == "Einde")
	await _shot("15_verloren")

	_waves.request_restart()
	await _wait(0.6)
	_expect("restart closes the end screen", _modal() == "")
	await _shot("16_herstart")
	_waves.set_phase(&"gewonnen")
	await _wait(1.6)
	await _shot("17_gewonnen")

	print("SCHERM FAIL" if _failed else "SCHERM PASS (%d shots in %s)" % [_shots, _folder])
	get_tree().quit(1 if _failed else 0)


## The hand panel through every state it has.
func _hand_panel(treasury: Object, towers: Object) -> void:
	_expect("the stroke in hand: its name, ready, the other two beside it", _reads("Naam") == "Drijfslag"
			and _reads("RustTekst") == "Slagvaardig" and _strokes_beside() == ["2 Boogslag", "3 Rolslag"])
	_stroke.select("boog")
	_stroke.strike()
	await _wait(0.9)
	_expect("a resting club says for how long", _reads("Naam") == "Boogslag" and _reads("RustTekst").begins_with("De kolf rust nog 2,")
			and _strokes_beside() == ["1 Drijfslag", "3 Rolslag"])
	await _shot("hand_1_rust")
	await _wait(2.3)
	_expect("and then it is ready again", _reads("RustTekst") == "Slagvaardig")
	_stroke.select("drijf")
	var structures: Object = ctx.service(&"structures")
	structures.select("vlonder")
	await _wait(0.2)
	_expect("a piece in hand: its price, and how to turn and fit it", _reads("Naam") == "Vlonder" and _reads("Bedrag") == "5"
			and _shown("Draaien") and _shown("Passen") and not _shown("Tekort") and not _shown("Kolf") and _strokes_beside().is_empty())
	await _shot("hand_2_stuk")
	structures.select("glijbaan")
	await _wait(0.2)
	_expect("the purse is short: by how much", _shown("Tekort") and _reads("Tekort") == "·  %d duiten te kort" % (900 - int(treasury.coins())))
	await _shot("hand_3_te_duur")
	structures.select("")
	towers.select("pijltoren")
	await _wait(0.2)
	_expect("a tower in hand: nothing to turn", _reads("Naam") == "Pijltoren" and not _shown("Draaien") and _shown("Doen"))
	towers.select("")
	_offer(&"stroke", OudeStroke.new())
	await _wait(0.2)
	_expect("a stroke service with only a label: the label, always ready", _shown("Hand") and _reads("Naam") == "Drijfslag"
			and _reads("RustTekst") == "Slagvaardig" and not _shown("Hint") and _strokes_beside().is_empty())
	await _shot("hand_4_oude_slag")
	_offer(&"stroke", null)
	await _wait(0.2)
	_expect("no stroke service and empty hands: no panel", not _shown("Hand"))
	await _shot("hand_5_geen_slag")
	_offer(&"stroke", _stroke)
	await _wait(0.2)


## Another service of that name for the screens; null: none.
func _offer(service_name: StringName, service: Object) -> void:
	for each: RefCounted in [ctx, _los.ctx if _los != null else null]:
		if each != null:
			each.provide(service_name, service)


## The hat rack: what each card says, taking a free hat, being refused a
## taken one, another face, and closing it.
func _hat_rack() -> void:
	var hats: Object = ctx.service(&"hats")
	if not (hats is NepHats):
		print("[nep] the real hats: the rack's states are not tried")
		return
	var me := ctx.net.local_id()
	var kolvers: Object = ctx.service(&"kolvers")
	var view := NepView.new()
	view.real = kolvers
	_offer(&"kolvers", view)
	var sounds: Array[String] = []
	ctx.bus.on(&"ui.sound", func(data: Dictionary) -> void: sounds.append(str(data["name"])))
	for none: Object in [null, NoHats.new()]:
		_offer(&"hats", none)
		sounds.clear()
		_press(KEY_K)
		await _wait(0.2)
		_expect("no hats (%s): K opens nothing and says so" % ("no service" if none == null else "no kinds"),
				_modal() == "" and _hud_line() == "Er zijn geen hoeden in dit spel." and sounds == ["fout"])
	_offer(&"hats", hats)
	hats.wear(me, "kaasbol")
	hats.wear(NepHats.OTHER, "klomp")

	_press(KEY_K)
	await _wait(0.8)
	_expect("K opens the hat rack", _modal() == "Kapstok" and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE)
	_expect("a card per hat, in order: mine, taken, free", _cards() == ["1 Kaasbol: Op je hoofd", "2 Klomp: Bezet", "3 Molen: Vrij", "4 Theepot: Vrij"])
	_expect("the keyboard is on the hat I wear", _focused() == "Hoed_kaasbol")
	# As near as the rack's scene says.
	var near := float(get_parent().get_node(^"scherm").find_child("Kapstok", true, false).get(&"view_zoom"))
	_expect("the kolver faces the player, nearer", view.mirrored and near > 1.0 and is_equal_approx(view.zoom, near))
	view.set_local_zoom(1.0)
	await _wait(0.2)
	_expect("a stroke that lets go of the view late does not undo it", is_equal_approx(view.zoom, near))
	await _shot("rek_1_open")
	_press(KEY_3)
	await _wait(0.3)
	_expect("3 takes the third hat", hats.hat_of(me) == "molen" and _cards()[2] == "3 Molen: Op je hoofd" and _cards()[0] == "1 Kaasbol: Vrij")
	await _shot("rek_2_genomen")

	hats.asked.clear()
	sounds.clear()
	_press(KEY_2)
	await _wait(0.2)
	_expect("a taken hat is refused, and the open rack says why", hats.asked.is_empty() and hats.hat_of(me) == "molen"
			and _rack_part("Regel").text == "Die hoed draagt al iemand." and sounds == ["fout"])
	await _shot("rek_3_bezet")
	await _wait(2.8)
	_expect("the refusal goes by itself", _rack_part("Regel").text.begins_with("Aan je hoed"))

	_press(KEY_TAB)
	await _wait(0.2)
	_expect("Tab walks to the next hat, no book", _modal() == "Kapstok" and _focused() == "Hoed_molen")
	_press(KEY_RIGHT)
	await _wait(0.2)
	_press(KEY_ENTER)
	await _wait(0.2)
	_expect("an arrow and Enter take the next", hats.hat_of(me) == "theepot")
	_click(_rack_part("Hoeden").get_child(0) as Control)
	await _wait(0.2)
	_expect("a click takes a free hat", hats.hat_of(me) == "kaasbol" and _cards()[0] == "1 Kaasbol: Op je hoofd")
	hats.wear(NepHats.OTHER, "molen")
	await _wait(0.2)
	_expect("another player's change shows at once", _cards().slice(1, 3) == ["2 Klomp: Vrij", "3 Molen: Bezet"])
	var face: int = hats.face_of(me)
	_click(_rack_part("AnderGezicht"))
	await _wait(0.2)
	_expect("the button gives another face, never 0", hats.face_of(me) != face and hats.face_of(me) > 0 and hats.hat_of(me) == "kaasbol")
	_expect("which a doll without a node taken cannot show yet", _rack_part("Regel").text == "Een ander gezicht! Je ziet het zodra je in het gildeboek een knoop neemt.")

	_press(KEY_ESCAPE)
	await _wait(0.8)
	_expect("Esc closes it and the view is the plain one", _modal() == "" and not view.mirrored and is_equal_approx(view.zoom, 1.0))
	_press(KEY_K)
	await _wait(0.1)
	_press(KEY_K)
	await _wait(0.8)
	_expect("K twice, quickly: closed, and the plain view again", _modal() == "" and not view.mirrored and is_equal_approx(view.zoom, 1.0))
	_offer(&"kolvers", kolvers)


## The cards on the rack, each as "key name: state".
func _cards() -> Array:
	return _rack_part("Hoeden").get_children().map(func(card: Node) -> String:
		return "%s %s: %s" % [(card.get_node(^"%Toets") as Label).text, (card.get_node(^"%Naam") as Label).text, (card.get_node(^"%Staat") as Label).text])


## A part of the hat rack by its unique name.
func _rack_part(part: String) -> Control:
	return get_parent().get_node(^"scherm").find_child("Kapstok", true, false).get_node("%" + part) as Control


func _focused() -> String:
	var focused := get_viewport().gui_get_focus_owner()
	return str(focused.name) if focused != null else ""


## What the line under the crosshair says.
func _hud_line() -> String:
	return (get_parent().get_node(^"scherm").find_child("Speelbeeld", true, false).get_node(^"%Regel") as Label).text


## The hand panel, or a part of it by its unique name.
## The sheet with the story lies over the sight: it stays while the player
## reads, and goes as soon as they wind up a stroke.
func _story_sheet() -> void:
	var sheet := get_parent().get_node(^"scherm").find_child("Verhaal", true, false) as Control
	var notes := sheet.get_parent()
	var told := {"kind": "intro", "title": "De Kaasmarkt", "place": "Veenwoude", "text": "Lang genoeg om te lezen. ".repeat(12)}
	ctx.bus.emit(&"campaign.story", told)
	await _wait(1.2)
	_expect("the story lies on its sheet", sheet.modulate.a > 0.9)
	_stroke.windup = 0.3
	await _wait(1.0)
	_expect("a wind-up sends the story away", sheet.modulate.a < 0.1)
	_stroke.windup = 0.0
	notes.set(&"story_makes_room", false)
	ctx.bus.emit(&"campaign.story", told)
	await _wait(0.8)
	_stroke.windup = 0.3
	await _wait(1.0)
	_expect("unless it is set to stay", sheet.modulate.a > 0.9)
	notes.set(&"story_makes_room", true)
	await _wait(1.0)
	_stroke.windup = 0.0
	_expect("the sheet is gone before the test goes on", sheet.modulate.a < 0.1)


func _part(part: String) -> Control:
	var hand: Node = get_parent().get_node(^"scherm").find_child("Hand", true, false)
	return hand as Control if part == "Hand" else hand.get_node("%" + part) as Control


func _reads(part: String) -> String:
	return (_part(part) as Label).text


func _shown(part: String) -> bool:
	return _part(part).is_visible_in_tree()


## The other strokes beside the one in hand, as "key name".
func _strokes_beside() -> Array:
	return _part("Slagen").get_children().map(func(row: Node) -> String:
		return "%s %s" % [(row.get_node(^"%Toets") as Label).text, (row.get_node(^"%Naam") as Label).text])


## The name of the screen scherm has open, or "". The mouse cannot be
## captured under xvfb, so the tests look at the screens instead.
func _choosing() -> bool:
	var book: Node = get_parent().get_node(^"scherm").find_child("Boek", true, false)
	return book != null and book.visible and book.call(&"is_choosing")


func _class() -> String:
	return str(ctx.service(&"classes").class_of(ctx.net.local_id()))


func _modal() -> String:
	var scherm: Node = get_parent().get_node_or_null(^"scherm")
	if scherm == null:
		return "?"
	var open: Variant = scherm.get(&"_open")
	return (open as Node).name if open is Node else ""


func _press(key: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.keycode = key
		event.pressed = pressed
		Input.parse_input_event(event)


func _click(control: Control) -> void:
	var at: Vector2 = get_viewport().get_final_transform() * control.get_global_transform_with_canvas() * (control.size * 0.5)
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = at
		event.global_position = at
		Input.parse_input_event(event)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _shot(state: String) -> void:
	if ctx.headless or not _only.is_empty() and not _only.has(state):
		return
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var path := "%s/%s.png" % [_folder, state]
	image.save_png(path)
	_shots += 1
	print("[nep] %s" % path)


func _expect(what: String, good: bool) -> void:
	print("[nep] %s %s" % ["ok  " if good else "FAIL", what])
	if not good:
		_failed = true
