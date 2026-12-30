extends "res://core/module.gd"
## Checks the build menu on the frozen test level:
##
##   godot --headless --path . -- --solo --ruleset=res://tests/oefenkaal.tscn --level=res://tests/oefenbaan.tscn \
##       --with=torens:res://modules/torens/torens.tscn --with=bouwsels:res://modules/bouwsels/bouwsels.tscn \
##       --with=bouwmenu:res://modules/bouwmenu/bouwmenu.tscn --with=test:res://tests/bouwmenu_module.gd
##
## First with the real towers and pieces: every kind they offer is listed
## once under the group its category names, taking one up goes through its
## own module, and the wheel reaches every kind. What it expects follows
## their kinds(), so a new kind needs no change here. Then with stand-in
## sources whose kinds are fixed, for the wheel's geometry, a category no
## group has, and a missing source. Without a window no key is read, so the
## wheel is driven through the service, which is what the keys call; the
## keys themselves are proven by the bouwwiel scenario of verify-torengolf.
## Stand-in "treasury" and "progress" come and go during the run.
## Prints BOUWMENU PASS or BOUWMENU FAIL and exits 0 or 1.

class NepSchatkist extends RefCounted:
	var purse := 1000

	func coins() -> int:
		return purse


class NepAanwas extends RefCounted:
	var open := false
	var nodes: Array[Dictionary] = []

	func unlocked(_id: String) -> bool:
		return open

	func team_nodes() -> Array[Dictionary]:
		return nodes


## A source of kinds with nothing behind it: what "towers" and "structures"
## are to the build menu.
class NepBron extends RefCounted:
	var list: Array[Dictionary] = []
	var chosen := ""
	var asked: Array[String] = []

	func _init(ids: Array, category: String) -> void:
		for id: String in ids:
			add(id, category)

	func add(id: String, category: String) -> void:
		list.append({"id": id, "label": id.capitalize(), "category": category, "cost": 10, "unlocked": true})

	func kinds() -> Array[Dictionary]:
		return list

	func select(kind: String) -> void:
		asked.append(kind)
		chosen = kind

	func selected() -> String:
		return chosen


var _failed := false
var _events: Array[String] = []
var _denied: Array[String] = []


func _module_setup() -> void:
	ctx.bus.on(&"buildmenu.opened", func(data: Dictionary) -> void:
		_events.append("opened %s" % data["group"]))
	ctx.bus.on(&"buildmenu.closed", func(data: Dictionary) -> void:
		_events.append("closed %s%s" % [data["picked"], " tap" if data["tap"] else ""]))
	ctx.bus.on(&"tower.denied", func(data: Dictionary) -> void:
		_denied.append(str(data["reason"])))
	ctx.bus.on(&"structure.denied", func(data: Dictionary) -> void:
		_denied.append(str(data["reason"])))


func _module_start() -> void:
	_run()


func _run() -> void:
	var menu := ctx.service(&"buildmenu")
	var towers := ctx.service(&"towers")
	var structures := ctx.service(&"structures")
	if menu == null or towers == null or structures == null:
		_finish("a service is missing")
		return
	await _frame()
	var purse := NepSchatkist.new()
	var progress := NepAanwas.new()
	ctx.provide(&"treasury", purse)
	ctx.provide(&"progress", progress)
	await _frame()
	await _real(menu, towers, structures, purse, progress)
	await _dazed(menu)
	ctx.withdraw(&"treasury")
	ctx.withdraw(&"progress")
	await _stand_ins(menu, towers, structures)
	_finish("")


# --- with the real towers and pieces -------------------------------------------

func _real(menu: Object, towers: Object, structures: Object, purse: NepSchatkist, progress: NepAanwas) -> void:
	var offered: Array[Dictionary] = []
	for kind: Dictionary in towers.kinds():
		offered.append({"id": kind["id"], "category": str(kind["category"]), "source": "towers", "cost": kind["cost"], "unlocked": kind["unlocked"]})
	for kind: Dictionary in structures.kinds():
		offered.append({"id": kind["id"], "category": str(kind["category"]), "source": "structures", "cost": kind["cost"], "unlocked": kind["unlocked"]})
		_expect("structures.kinds() names no key for %s" % kind["id"], not kind.has("key"), kind.keys())
	var groups: Array = menu.groups()
	var order: Array = menu.get(&"wheel_groups").map(func(group: Resource) -> String: return str(group.get(&"id")))
	var ids: Array = groups.map(func(group: Dictionary) -> String: return group["id"])
	_expect("the groups that have kinds, in wheel order", ids == order.filter(func(id: String) -> bool: return ids.has(id)) and not ids.is_empty(), ids)
	_expect("the wheel ships with torens, aanvoer, basis, glijbanen, navigatie", order == ["torens", "aanvoer", "basis", "glijbanen", "navigatie"], order)
	var listed := {}
	for index in groups.size():
		var group: Dictionary = groups[index]
		_check("%s lies at its place on the wheel" % group["id"], group["angle"], index * TAU / groups.size(), 0.001)
		_expect("%s has a name" % group["id"], str(group["label"]) != "", group["label"])
		var kinds: Array = group["kinds"]
		for slot in kinds.size():
			var kind: Dictionary = kinds[slot]
			listed[kind["id"]] = int(listed.get(kind["id"], 0)) + 1
			_expect("%s is listed under its category, with key %d" % [kind["id"], slot + 1],
					str(kind["category"]) == group["id"] and kind["group"] == group["id"] and kind["key"] == str(slot + 1), kind)
	for kind in offered:
		_expect("%s is listed once" % kind["id"], listed.get(kind["id"], 0) == 1, listed.get(kind["id"], 0))
		var found := _kind(menu, kind["id"])
		_expect("%s keeps its source, cost and lock" % kind["id"], found.get("source") == kind["source"]
				and found.get("cost") == kind["cost"] and found.get("unlocked") == kind["unlocked"] and found.get("affordable") == true, found)
	_expect("nothing else is listed", listed.size() == offered.size(), listed.keys())
	var locked: Array = offered.filter(func(kind: Dictionary) -> bool: return not kind["unlocked"])
	var open: Array = offered.filter(func(kind: Dictionary) -> bool: return kind["unlocked"])
	_expect("some kinds are locked and some are not", not locked.is_empty() and not open.is_empty(), [locked.size(), open.size()])
	purse.purse = 0
	await _frame()
	var dear: Array = offered.filter(func(kind: Dictionary) -> bool: return kind["cost"] > 0 and _kind(menu, kind["id"])["affordable"])
	_expect("an empty purse affords nothing that costs", dear.is_empty(), dear)
	purse.purse = 1000
	await _frame()

	var state: Dictionary = menu.state()
	_expect("at rest: closed, set to open on the first group, nothing in hand",
			not state["open"] and state["group"] == ids[0] and state["selected"] == "" and state["hover"] == "", state)

	# Taking a kind up goes through its own module and the wheel opens on its group.
	var piece: Dictionary = open.filter(func(kind: Dictionary) -> bool: return kind["source"] == "structures")[0]
	var tower: Dictionary = open.filter(func(kind: Dictionary) -> bool: return kind["source"] == "towers")[0]
	_events.clear()
	_expect("pick takes up a piece", menu.pick(piece["id"]) and structures.selected() == piece["id"] and menu.selected() == piece["id"], structures.selected())
	_expect("and the wheel opens on its group", menu.state()["group"] == piece["category"], menu.state()["group"])
	_expect("pick takes up a tower, and the piece is put away", menu.pick(tower["id"]) and towers.selected() == tower["id"] and structures.selected() == "", [towers.selected(), structures.selected()])
	_expect("the wheel opens on the tower's group", menu.state()["group"] == tower["category"], menu.state()["group"])
	_expect("pick('') puts everything away", menu.pick("") and menu.selected() == "", menu.selected())
	_expect("an unknown kind is refused", not menu.pick("bestaat_niet") and menu.selected() == "", menu.selected())
	_denied.clear()
	var before: String = menu.state()["group"]
	_expect("a locked kind is refused, with the reason", not menu.pick(locked[0]["id"]) and menu.selected() == "" and _denied == ["Nog op slot"], _denied)
	_expect("and the wheel does not open on its group for it", menu.state()["group"] == before or locked[0]["category"] == before, menu.state()["group"])

	# What the wheel's text needs: how a locked kind is unlocked, and what
	# letting go does with the pointer on it.
	_expect("a locked kind without a guild node to unlock it says nothing more", _kind(menu, locked[0]["id"])["unlock"] == "", _kind(menu, locked[0]["id"]))
	progress.nodes = [{"id": "knoop", "unlocks": locked[0]["id"], "cost": 2}]
	await _frame()
	_expect("with one it names the guild and its price", _kind(menu, locked[0]["id"])["unlock"] == "Gilde, 2 punten"
			and _kind(menu, open[0]["id"])["unlock"] == "", [_kind(menu, locked[0]["id"])["unlock"], _kind(menu, open[0]["id"])["unlock"]])
	_point_at(menu, locked[0]["id"])
	state = menu.state()
	_expect("pointed at, a locked kind is aimed and letting go is refused", state["aimed"].get("id") == locked[0]["id"] and state["let_go"] == "refuse", [state["aimed"].get("id"), state["let_go"]])
	_point_at(menu, open[0]["id"])
	state = menu.state()
	_expect("an unlocked one is taken up", state["aimed"].get("id") == open[0]["id"] and state["let_go"] == "take", [state["aimed"].get("id"), state["let_go"]])
	menu.close_wheel(false)
	_expect("closed, nothing is aimed and letting go does nothing", menu.state()["aimed"].is_empty() and menu.state()["let_go"] == "", menu.state())

	# The number keys are the wheel's: closed, they are somebody else's.
	var slot := int(_kind(menu, tower["id"])["key"]) - 1
	_expect("with the wheel closed a number key takes nothing", not menu.pick_slot(slot) and menu.selected() == "" and menu.key_of(tower["id"]) == "", menu.selected())
	menu.open_wheel()
	_steer_to(menu, _at(_group(menu, tower["category"])["angle"], 0.3))
	_expect("open, it names the key of a kind it shows", menu.key_of(tower["id"]) == str(slot + 1) and menu.key_of(piece["id"]) == "", menu.key_of(tower["id"]))
	_expect("a key without a kind does nothing", not menu.pick_slot(99) and menu.selected() == "" and menu.wheel_open(), menu.selected())
	_expect("and a number key takes the kind in its slot", menu.pick_slot(slot) and towers.selected() == tower["id"] and not menu.wheel_open(), towers.selected())
	menu.pick("")

	# A kind taken up behind the menu's back sets the group the wheel opens on too.
	progress.open = true
	await _frame()
	var far: Dictionary = locked.filter(func(kind: Dictionary) -> bool: return kind["category"] != tower["category"]).front()
	ctx.service(StringName(far["source"])).select(far["id"])
	_expect("the wheel opens on the group of a kind taken up elsewhere", menu.state()["group"] == far["category"] and menu.selected() == far["id"], menu.state())
	menu.pick("")

	# The wheel reaches every kind: toward its group, out, and along the ring.
	groups = menu.groups()
	for group: Dictionary in groups:
		for kind: Dictionary in group["kinds"]:
			var inner: Dictionary = _point_at(menu, kind["id"])
			var outer: Dictionary = menu.state()
			_expect("the wheel reaches %s by way of %s" % [kind["id"], group["id"]],
					inner["hover_group"] == group["id"] and outer["hover_group"] == group["id"] and outer["hover"] == kind["id"] and outer["shown"] == group["id"], [inner["hover_group"], outer["hover"]])
			var took: String = menu.release_wheel()
			_expect("letting go takes %s up" % kind["id"], took == kind["id"] and menu.selected() == kind["id"] and not menu.state()["open"] and menu.state()["group"] == group["id"], [took, menu.selected()])
			# Only the direction counts: a flick straight at a kind that
			# lies within its group's own part of the wheel takes it too.
			if absf(angle_difference(group["angle"], kind["angle"])) < float(group["half"]) - 0.02:
				menu.pick("")
				menu.open_wheel()
				menu.steer(_at(kind["angle"], 0.3))
				var near: String = menu.state()["hover"]
				menu.steer(_at(kind["angle"], 5.0))
				_expect("a flick straight at %s points at it, near and far" % kind["id"], near == kind["id"] and menu.state()["hover"] == kind["id"] and (menu.state()["pointer"] as Vector2).length() <= 1.001, [near, menu.state()["hover"]])
				_expect("left mouse or letting go there takes it", menu.close_wheel() == kind["id"] and menu.selected() == kind["id"], menu.selected())
	menu.pick("")


# --- with stand-in sources -------------------------------------------------------

func _stand_ins(menu: Object, real_towers: Object, real_structures: Object) -> void:
	var towers := NepBron.new(["t1", "t2", "t3", "t4", "t5", "t6"], "torens")
	var pieces := NepBron.new(["b1"], "basis")
	pieces.add("n1", "navigatie")
	pieces.add("n2", "navigatie")
	pieces.add("r1", "raar")
	ctx.provide(&"towers", towers)
	ctx.provide(&"structures", pieces)
	await _frame()
	var groups: Array = menu.groups()
	var ids: Array = groups.map(func(group: Dictionary) -> String: return group["id"])
	_expect("an empty group is left out; an unknown category goes under the rest", ids == ["torens", "basis", "navigatie", "overig"], ids)
	_expect("the kind without a group is listed there", _kind(menu, "r1").get("group") == "overig", _kind(menu, "r1"))
	_expect("and can be taken up", menu.pick("r1") and pieces.chosen == "r1" and menu.state()["group"] == "overig", pieces.asked)
	menu.pick("")
	var fan: Array = groups[0]["kinds"].map(func(kind: Dictionary) -> float: return rad_to_deg(angle_difference(0.0, kind["angle"])))
	_expect("six kinds fan out wider than their quarter", _near(fan, [-75.0, -45.0, -15.0, 15.0, 45.0, 75.0]), fan)
	var pair: Array = groups[2]["kinds"].map(func(kind: Dictionary) -> float: return rad_to_deg(kind["angle"]))
	_expect("two kinds share their quarter, key 1 on the left", _near(pair, [202.5, 157.5]) and groups[2]["turn"] == -1 and groups[0]["turn"] == 1, pair)

	# Opening, the middle, and leaving without choosing.
	menu.pick("b1")
	menu.pick("")
	_events.clear()
	_expect("the wheel opens on the group last taken from, pointing at nothing", menu.open_wheel() and menu.wheel_open()
			and menu.state()["shown"] == "basis" and menu.state()["hover"] == "" and menu.state()["pointer"] == Vector2.ZERO, menu.state())
	_expect("it does not open twice", not menu.open_wheel(), _events)
	_expect("letting go at once with empty hands does nothing", menu.state()["let_go"] == "nothing" and menu.state()["aimed"].is_empty(), menu.state()["let_go"])
	menu.steer(Vector2(0.1, 0.05))
	_expect("the middle points at nothing", menu.state()["hover"] == "" and menu.state()["hover_group"] == "", menu.state())
	menu.steer(Vector2(0.0, -0.4))
	_expect("up is the first group", menu.state()["hover_group"] == "torens" and menu.state()["shown"] == "torens", menu.state())
	_steer_to(menu, Vector2.ZERO)
	_expect("back in the middle nothing is pointed at; the group's kinds still show", menu.state()["hover"] == "" and menu.state()["shown"] == "torens", menu.state())
	await get_tree().create_timer(float(menu.get(&"tap_seconds")) + 0.15).timeout
	_expect("after a while letting go there does nothing", menu.state()["let_go"] == "nothing", menu.state()["let_go"])
	_expect("letting go there chooses nothing", menu.release_wheel() == "" and menu.selected() == "" and not menu.state()["open"], menu.selected())
	_expect("and it will open on the same group again", menu.state()["group"] == "basis" and _events == ["opened basis", "closed "], _events)

	# Near the middle the pointer changes group freely; on the ring of kinds
	# it holds on to its group for as far as that group's kinds fan out.
	menu.open_wheel()
	_steer_to(menu, _at(deg_to_rad(80.0), 0.3))
	_expect("near the middle, toward the right: the group there", menu.state()["hover"] == "b1", menu.state()["hover"])
	_steer_to(menu, _at(0.0, 0.3))
	_steer_to(menu, _at(0.0, 1.0))
	_expect("up and out: a kind of the first group", menu.state()["hover"] == "t3" or menu.state()["hover"] == "t4", menu.state()["hover"])
	_steer_to(menu, _at(deg_to_rad(80.0), 1.0))
	_expect("along the ring to the right: still that group, its last kind", menu.state()["hover"] == "t6" and menu.state()["hover_group"] == "torens", menu.state()["hover"])
	_steer_to(menu, _at(deg_to_rad(100.0), 1.0))
	_expect("past the end of its fan: the group there", menu.state()["hover"] == "b1", menu.state()["hover"])
	_steer_to(menu, _at(deg_to_rad(80.0), 1.0))
	_expect("and back: that group keeps the pointer in its own quarter", menu.state()["hover"] == "b1", menu.state()["hover"])
	_expect("right mouse (closing without choosing) takes nothing", menu.close_wheel(false) == "" and menu.selected() == "", menu.selected())

	# A short tap puts away what is in hand; a number key with the wheel open
	# takes from the group it shows.
	_events.clear()
	menu.open_wheel()
	_expect("a tap with empty hands does nothing", menu.release_wheel() == "" and menu.selected() == "" and menu.state()["group"] == "basis"
			and _events == ["opened basis", "closed  tap"], _events)
	menu.pick("t2")
	menu.open_wheel()
	_expect("opening the wheel keeps what is in hand; a tap would put it away", menu.selected() == "t2" and menu.state()["let_go"] == "put_away", menu.state())
	_expect("a tap puts it away", menu.release_wheel() == "" and menu.selected() == "" and not menu.wheel_open(), menu.selected())
	menu.pick("t2")
	menu.open_wheel()
	await get_tree().create_timer(float(menu.get(&"tap_seconds")) + 0.15).timeout
	_expect("a long hold without steering keeps it", menu.state()["let_go"] == "nothing" and menu.release_wheel() == "" and menu.selected() == "t2", menu.selected())
	menu.pick("")
	menu.open_wheel()
	_steer_to(menu, _at(PI, 0.3))
	_expect("the keys are those of the group the wheel shows", menu.key_of("n2") == "2" and menu.key_of("b1") == "", [menu.key_of("n2"), menu.key_of("b1")])
	_expect("a number key takes from the group the wheel shows, and closes it", menu.pick_slot(1) and pieces.chosen == "n2" and not menu.state()["open"] and menu.state()["group"] == "navigatie", pieces.chosen)
	menu.pick("")

	# A missing source leaves its kinds out; the wheel shrinks to what is left.
	ctx.withdraw(&"towers")
	await _frame()
	groups = menu.groups()
	ids = groups.map(func(group: Dictionary) -> String: return group["id"])
	_expect("without towers their group is gone", ids == ["basis", "navigatie", "overig"], ids)
	_check("and the others share the wheel", groups[1]["angle"], TAU / 3.0, 0.001)
	_expect("a tower cannot be taken up", not menu.pick("t1"), towers.asked)
	menu.open_wheel()
	menu.steer(_at(0.0, 1.0))
	_expect("the wheel still works", menu.release_wheel() == "b1" and pieces.chosen == "b1", pieces.chosen)
	menu.pick("")
	ctx.provide(&"towers", towers)
	ctx.withdraw(&"structures")
	await _frame()
	ids = menu.groups().map(func(group: Dictionary) -> String: return group["id"])
	_expect("without structures only the towers are left", ids == ["torens"], ids)
	menu.open_wheel()
	_steer_to(menu, _at(_kind(menu, "t1")["angle"], 1.0))
	_expect("and the wheel reaches them", menu.release_wheel() == "t1" and towers.chosen == "t1", towers.chosen)
	ctx.withdraw(&"towers")
	await _frame()
	_expect("without either there is nothing to open", menu.groups().is_empty() and not menu.open_wheel() and menu.state()["group"] == "" and not menu.pick_slot(0), menu.state())
	ctx.provide(&"towers", real_towers)
	ctx.provide(&"structures", real_structures)
	await _frame()
	_expect("the real sources are back", not menu.groups().is_empty() and str(menu.debug_text()).begins_with("buildmenu:"), menu.debug_text())
	_expect("the wheel key has a name", menu.wheel_key() != "", menu.wheel_key())


# --- helpers ---------------------------------------------------------------

## The point `distance` wheel units out at `angle` (0 up, clockwise).
func _at(angle: float, distance: float) -> Vector2:
	return Vector2(sin(angle), -cos(angle)) * distance


## Opens the wheel and steers to the kind `id`: toward its group, then out
## to its card. Returns the state on the way, near the middle.
func _point_at(menu: Object, id: String) -> Dictionary:
	var kind := _kind(menu, id)
	var group: Dictionary = menu.groups().filter(func(entry: Dictionary) -> bool: return entry["id"] == kind["group"])[0]
	menu.open_wheel()
	_steer_to(menu, _at(group["angle"], 0.3))
	var inner: Dictionary = menu.state()
	_steer_to(menu, _at(kind["angle"], 1.0))
	return inner


## Moves the wheel's pointer to `point` in one motion.
func _steer_to(menu: Object, point: Vector2) -> void:
	menu.steer(point - (menu.state()["pointer"] as Vector2))


func _group(menu: Object, id: String) -> Dictionary:
	return menu.groups().filter(func(group: Dictionary) -> bool: return group["id"] == id)[0]


func _kind(menu: Object, id: String) -> Dictionary:
	for group: Dictionary in menu.groups():
		for kind: Dictionary in group["kinds"]:
			if kind["id"] == id:
				return kind
	return {}


func _near(found: Array, wanted: Array) -> bool:
	if found.size() != wanted.size():
		return false
	for index in found.size():
		if absf(float(found[index]) - float(wanted[index])) > 0.01:
			return false
	return true


## The menu reads its sources once per frame.
func _frame() -> void:
	await get_tree().process_frame
	await get_tree().process_frame


## Dazed: what is in hand falls out of it, and nothing can be taken up.
func _dazed(menu: Object) -> void:
	menu.pick("pijltoren")
	_check("a tower in hand", 1.0 if menu.selected() == "pijltoren" else 0.0, 1.0, 0.0)
	ctx.bus.emit(&"kolver.dazed", {"peer": ctx.net.local_id(), "seconds": 0.3, "by": 0})
	await _frame()
	_check("a daze takes it away", 1.0 if menu.selected() == "" else 0.0, 1.0, 0.0)
	_check("nothing can be taken up", 1.0 if menu.pick("pijltoren") or menu.open_wheel() else 0.0, 0.0, 0.0)
	for tick in 40:
		await get_tree().physics_frame
	_check("until it is over", 1.0 if menu.pick("pijltoren") else 0.0, 1.0, 0.0)
	ctx.bus.emit(&"kolver.mind", {"away": true})
	await _frame()
	_check("a mind that leaves puts it away", 1.0 if menu.selected() == "" and not menu.wheel_open() else 0.0, 1.0, 0.0)
	_check("and the wheel stays shut", 1.0 if menu.open_wheel() else 0.0, 0.0, 0.0)
	ctx.bus.emit(&"kolver.mind", {"away": false})
	_check("until it is back", 1.0 if menu.open_wheel() else 0.0, 1.0, 0.0)
	menu.close_wheel(false)
	await _frame()


func _check(what: String, found: float, wanted: float, margin: float) -> void:
	_expect(what, absf(found - wanted) <= margin, "%.3f, wanted %.3f" % [found, wanted])


func _expect(what: String, good: bool, found: Variant) -> void:
	print("[bouwmenu] %s %s: %s" % ["ok  " if good else "FAIL", what, found])
	if not good:
		_failed = true


func _finish(why: String) -> void:
	if why != "":
		_failed = true
		print("[bouwmenu] %s" % why)
	print("BOUWMENU FAIL" if _failed else "BOUWMENU PASS")
	get_tree().quit(1 if _failed else 0)
