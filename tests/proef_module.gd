extends "res://core/module.gd"
## The way from the workshop to a match and back, with everybody: the host changes a
## number of Stroe, a friend asks to try it, all three get the match that is made from
## the document, the third only comes when it is under way, somebody changes something
## meanwhile, and back in the workshop the document has it all and undo still works. Run
## by tests/proef_net.slarp.
##
## --proef=host | client | late

const STROE := "veldtochten/wiron/stroe"
const HILL := STROE + ":place/Land/Westdonk"
const KEY := "proef_toets"     # in the session: how far this peer is

var _role := "host"
var _failed := false
var _workshop: Object
var _seen := {}


func _module_setup() -> void:
	_role = str(ctx.args.get("proef", "host"))
	_failed = bool(ctx.session.get(KEY + "_mis", false))
	ctx.net.on_event(&"proef:seen", func(_from: int, said: Variant) -> void: _seen[said[0]] = said[1])
	ctx.net.on_host_event(&"proef:end", func(_from: int, _said: Variant) -> void:
		if _role != "host":
			_end())


func _module_teardown() -> void:
	ctx.session[KEY + "_mis"] = _failed


func _module_start() -> void:
	_workshop = ctx.service(&"workshop")
	var stage := int(ctx.session.get(KEY, 0))
	ctx.session[KEY] = stage + 1
	if _workshop.trying:
		_in_match()
	elif stage == 0 and _role != "late":
		call("_before_" + _role)
	elif stage > 0:
		_after()


func _before_host() -> void:
	await _until(func() -> bool: return _workshop.is_open(), "the document opens")
	_expect((await _ask({"do": "change", "ops": [{"op": "set", "at": HILL, "key": "height", "value": 4.5}]})).get("ok"), "the host makes a hill higher")
	var why: Array = []
	_workshop.try_file("wereldkaart", func(said: String) -> void: why.append(said))
	_expect(why.size() == 1 and why[0] != "", "what is not there cannot be tried: %s" % [why])


func _before_client() -> void:
	await _until(func() -> bool: return _reads(HILL, "height") == 4.5, "the client sees it")
	_workshop.try_file(STROE)


func _in_match() -> void:
	await _until(func() -> bool: return ctx.markers(&"veld").size() > 0, "%s has the level" % _role)
	for i in 5:
		await get_tree().physics_frame
	var golven := ctx.service(&"waves")
	var seen := {"height": snappedf(_ground(), 0.01), "modules": get_parent().get_child_count(), "waves": golven != null}
	ctx.net.send_to_host(&"proef:seen", [_role, seen])
	if _role != "host":
		return
	await _until(func() -> bool: return _seen.size() == 3, "all three are in the match")
	_expect(_seen["host"]["height"] == _seen["client"]["height"] and _seen["host"]["height"] == _seen["late"]["height"], "on the same ground: %s" % [_seen])
	_expect(_seen["host"]["height"] > 3.5, "with the hill as it was changed")
	_expect((await _ask({"do": "change", "ops": [{"op": "set", "at": HILL, "key": "height", "value": 2.0}]})).get("ok"), "the document changes while they play")
	_workshop.back()


func _after() -> void:
	await _until(func() -> bool: return _workshop.is_open() and _reads(HILL, "height") == 2.0, "%s is back, with what changed meanwhile" % _role)
	if _role != "host":
		ctx.net.send_to_host(&"proef:seen", [_role, true])
		return
	await _until(func() -> bool: return _seen.size() == 2, "the others are back too")
	_expect((await _ask({"do": "undo"})).get("ok") and _reads(HILL, "height") == 4.5, "undo of what was done in the match")
	_expect((await _ask({"do": "undo"})).get("ok") and _reads(HILL, "height") != 4.5, "and of what was done before it")
	ctx.net.broadcast(&"proef:end")
	await _until(func() -> bool: return ctx.net.ready_peers().size() == 1, "the others have left")
	print("PROEF %s" % ("FAIL" if _failed else "PASS"))
	get_tree().quit(1 if _failed else 0)


func _end() -> void:
	for i in 30:
		await get_tree().physics_frame
	get_tree().quit(1 if _failed else 0)


## The ground on top of the hill, as the physics have it.
func _ground() -> float:
	var hit: Dictionary = ctx.physics.ray(Vector3(-46, 60, -9), Vector3(-46, -20, -9))
	return hit["position"].y if not hit.is_empty() else -99.0


func _ask(request: Dictionary) -> Dictionary:
	var got: Array = []
	_workshop.ask(JSON.stringify(request), func(answer: String) -> void: got.append(JSON.parse_string(answer)))
	while got.is_empty():
		await get_tree().process_frame
	return got[0]


func _reads(at: String, key: String) -> Variant:
	if not _workshop.is_open():
		return null
	var got: Array = []
	_workshop.ask(JSON.stringify({"do": "look", "at": at}), func(answer: String) -> void: got.append(JSON.parse_string(answer)))
	return got[0]["thing"]["keys"].get(key) if got[0].get("ok") else null


func _until(what: Callable, label: String) -> void:
	for i in 2400:
		if what.call():
			_expect(true, label)
			return
		await get_tree().physics_frame
	_expect(false, label)


func _expect(good: Variant, label: String) -> bool:
	print("[proeftoets] %s %s" % ["ok  " if good else "FAIL", label])
	if not good:
		_failed = true
	return bool(good)
