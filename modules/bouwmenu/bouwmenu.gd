extends "res://core/module.gd"
## The build menu: everything the local player can build, sorted into groups,
## and the choosing of one kind. It builds nothing itself: it tells the module
## that owns the kind (towers, structures) to take it up, and that module
## shows the ghost and places it.
##
## The build wheel. Hold Q and it opens around the crosshair: the groups lie
## in a ring around the middle, the kinds of the group pointed at fan out
## beyond it. Steer with the mouse and let go: the kind pointed at is taken
## up. Only the direction counts, so a flick is enough. Near the middle the
## pointer changes group freely; out on the ring of kinds it holds on to the
## group, so it can slide along all of that group's kinds. Letting go in the
## middle, right mouse or Esc chooses nothing; left mouse chooses at once.
## While the wheel is open the mouse steers the wheel only: the view does not
## turn, a stroke being wound up is put down, and no stroke, blast, placement
## or other key goes off (scherm leaves Tab and C to it). Walking goes on.
## Beside it the scherm module shows what letting go would do, from state().
##
## The build wheel opens on the group of the kind that was taken up last. With
## it open the number keys take the kinds of the group it shows (1 is the
## first). A short tap of Q puts away what is in hand; with empty hands it does
## nothing. With the build wheel closed this module has no other key: the
## number keys are then the stroke's.
##
## The groups are the resources in `wheel_groups`, in wheel order: the first
## at the top, then clockwise. A group's kinds fan out in the order of their
## number keys: left to right, or top to bottom. A group without kinds is left
## out, so the wheel has as many parts as there is to choose from. The wheel is described in units of its own size (see
## state()), so whoever draws it draws what is steered.
## This module draws nothing; the scherm module shows the build wheel and what
## is in hand.
##
## Uses "towers" and "structures" (kinds, select, selected), "treasury"
## (coins), "progress" (team_nodes, for how a locked kind is unlocked) and
## "stroke" (cancel). Every one of them may be missing: a missing source
## leaves its kinds out. A dazed kolver ("kolvers".dazed_left, "kolver.dazed")
## builds nothing: what was in hand goes away and the wheel stays shut.
##
## Service "buildmenu":
##   groups() -> Array[Dictionary]   the groups that have kinds, in wheel order:
##       [{id, label, icon, angle, half, step, turn, kinds}]
##       angle: the middle of its part of the wheel, in radians, 0 is up,
##       clockwise; half: half the width of that part; step: the angle
##       between two of its kinds; turn: 1 when its kinds follow the clock,
##       -1 when they run against it, so that they read left to right over
##       the top and the bottom, top to bottom down the sides. kinds: the
##       entries of towers.kinds() and structures.kinds() with, added: source ("towers"
##       or "structures"), group (the id of the group it is listed under), key
##       (the number key that takes it in its group, "" beyond the ninth),
##       angle (where it stands on the ring), affordable (the purse holds its
##       cost) and unlock (how the guild unlocks it, such as "Gilde, 2
##       punten"; "" when it is unlocked or no node of the guild unlocks it).
##       The dictionaries are the menu's own, made again once a frame: read
##       them, do not change them.
##   state() -> {open, group, shown, hover_group, hover, aimed, let_go, pointer, selected, dead, ring}
##       group: the group the wheel opens on. With it open: shown: the group
##       whose kinds fan out; hover_group and hover: the group and kind pointed at,
##       "" in the middle; aimed: the entry of that kind, {} in the middle;
##       let_go: what letting go of the wheel key does now: "take" (takes up
##       the kind pointed at), "refuse" (it is locked: nothing is taken),
##       "put_away" (a tap: what is in hand), "nothing", or "" while it is
##       closed;
##       pointer: a Vector2, 1 long at the ring of kinds, +y down. selected:
##       the kind in hand, or "". dead and ring: the exports dead_zone and
##       kinds_from.
##   pick(id) -> bool                take up a kind by its id; "" puts away
##                                   what is in hand. False when it is unknown,
##                                   locked or its module is gone.
##   pick_slot(slot) -> bool         what a number key does (0 is key 1): takes
##                                   a kind of the group the open wheel shows;
##                                   false while the wheel is closed
##   selected() -> String            the kind in hand, or ""
##   wheel_open() -> bool            the cheap part of state(), for every frame
##   open_wheel() -> bool, steer(delta), close_wheel(choose := true) -> String,
##   release_wheel() -> String       the wheel, as the keys and the mouse
##                                   drive it; steer() takes wheel units
##   wheel_key() -> String           what is printed on the key that opens it
##   key_of(id) -> String            the number key that takes this kind now:
##                                   "" while the wheel is closed or shows
##                                   another group
## Bus, local only: emits "buildmenu.opened" {group}, "buildmenu.closed"
##   {picked, tap} (picked: the kind taken up or ""; tap: it was a short
##   tap). Follows "towers.mode" and "structures.mode": the wheel also opens on
##   the group of a kind taken up by any other way. On "kolver.dazed" and
##   "kolver.mind" {away} it puts everything away, and while the mind is away the
##   wheel stays shut.
## Net: nothing. Choosing is local; building goes through the kind's module.
## Keys: Q (bouwmenu_wiel), and while the wheel is open 1 to 9
##   (bouwmenu_1..9), both mouse buttons, the mouse wheel, Esc and every other key press.

const InputUtil = preload("res://core/input_util.gd")
const Pad = preload("res://core/pad.gd")
const Clock = preload("res://core/clock.gd")

## The services whose kinds the menu lists, in this order.
const SOURCES: Array[StringName] = [&"towers", &"structures"]
## How many kinds of a group have a number key.
const SLOT_KEYS := 9

## The groups of the wheel, in wheel order: the first at the top, then
## clockwise. A kind is listed under the group its `category` names.
@export var wheel_groups: Array[Bouwgroep] = []
## Where a kind goes whose category no group has, so it stays reachable. It
## joins the wheel after the others, only when there is such a kind.
@export var rest_group: Bouwgroep

@export_group("Wheel")
## How far the mouse travels from the middle of the wheel to the ring of
## kinds, in pixels of mouse movement (screen pixels, the same at every
## window size). Lower is a quicker wheel. 320 is about a centimetre at
## 800 dpi: a flick is enough.
@export_range(60.0, 1200.0, 10.0) var steer_pixels := 320.0
## The middle of the wheel, as a share of the way to the ring of kinds.
## Inside it nothing is pointed at: letting go there chooses nothing. 0.25 of
## 320 is 80 pixels, so the twitch of a hand pressing Q chooses nothing.
@export_range(0.05, 0.45, 0.01) var dead_zone := 0.25
## From this share of the way out the pointer holds on to its group and
## chooses between that group's kinds. Nearer the middle it changes group.
@export_range(0.2, 0.95, 0.01) var kinds_from := 0.6
## The least angle between two kinds on the ring, in degrees. A group with
## many kinds fans out wider than its own part of the wheel.
@export_range(10.0, 90.0, 1.0) var kind_step_deg := 30.0
## The most angle between two kinds, in degrees. A group with few kinds
## spreads them over its part of the wheel, up to this.
@export_range(10.0, 180.0, 1.0) var kind_step_max_deg := 45.0
## Letting go of the wheel key within this many seconds, without steering,
## is a tap: it puts away what is in hand.
@export_range(0.0, 1.0, 0.01) var tap_seconds := 0.25
## On a controller the right stick points straight at a kind. Nearer the
## middle than this it says nothing, and what it pointed at last stays.
@export_range(0.2, 0.95, 0.01) var stick_from := 0.5

## The group the wheel opens on: the one of the kind taken up last.
var _group := ""
## Kind id -> true: its unknown category has been reported.
var _warned: Dictionary = {}
var _cache: Array[Dictionary] = []
var _cache_frame := -1

var _open := false
## The wheel was opened by its key, so it closes when that key or the
## captured mouse is lost.
var _by_key := false
var _pointer := Vector2.ZERO
var _shown := ""
var _hover_group := ""
var _hover := ""
## The pointer left the middle or a number key was used since it opened.
var _steered := false
var _opened_at := 0.0
## The local player's mind is out: nobody is there to build.
var _mind_away := false
## Mouse buttons pressed while the wheel was open: their release is not for
## anyone else either.
var _swallow: Dictionary = {}
var _stick_out := false


func _module_setup() -> void:
	InputUtil.ensure_key(&"bouwmenu_wiel", KEY_Q)
	InputUtil.ensure_pad(&"bouwmenu_wiel", JOY_BUTTON_RIGHT_SHOULDER)
	InputUtil.ensure_stick(&"bouwmenu_links", JOY_AXIS_RIGHT_X, -1.0)
	InputUtil.ensure_stick(&"bouwmenu_rechts", JOY_AXIS_RIGHT_X, 1.0)
	InputUtil.ensure_stick(&"bouwmenu_op", JOY_AXIS_RIGHT_Y, -1.0)
	InputUtil.ensure_stick(&"bouwmenu_neer", JOY_AXIS_RIGHT_Y, 1.0)
	for slot in SLOT_KEYS:
		InputUtil.ensure_key(_slot_action(slot), (KEY_1 + slot) as Key)
	ctx.bus.on(&"towers.mode", _on_mode)
	ctx.bus.on(&"structures.mode", _on_mode)
	ctx.bus.on(&"kolver.dazed", _on_dazed)
	ctx.bus.on(&"kolver.mind", _on_mind)
	ctx.provide(&"buildmenu", self)


# --- service: the catalogue --------------------------------------------------

func groups() -> Array[Dictionary]:
	var frame := Engine.get_process_frames()
	if frame != _cache_frame:
		_cache = _collect()
		_cache_frame = frame
	return _cache


func state() -> Dictionary:
	var aimed := _find_kind(_hover) if _open else {}
	return {
		"open": _open, "group": _current(), "shown": _shown if _open else "",
		"hover_group": _hover_group, "hover": _hover, "aimed": aimed, "let_go": _let_go(aimed),
		"pointer": _pointer, "selected": selected(), "dead": dead_zone, "ring": kinds_from,
	}


func selected() -> String:
	for source in SOURCES:
		var service := ctx.service(source)
		if service != null and service.has_method("selected"):
			var kind := str(service.selected())
			if kind != "":
				return kind
	return ""


func pick(id: String) -> bool:
	if id == "":
		for source in SOURCES:
			var owner_service := ctx.service(source)
			if owner_service != null and owner_service.has_method("select"):
				owner_service.select("")
		return true
	if _is_dazed():
		return false
	var kind := _find_kind(id)
	if kind.is_empty():
		return false
	var service := ctx.service(StringName(str(kind["source"])))
	if service == null or not service.has_method("select"):
		return false
	_rest_stroke()
	service.select(id)
	if service.has_method("selected") and str(service.selected()) != id:
		return false
	_group = str(kind["group"])
	return true


func pick_slot(slot: int) -> bool:
	if not _open:
		return false
	var kinds: Array = _find_group(_shown).get("kinds", [])
	if slot < 0 or slot >= kinds.size():
		return false
	var id := str((kinds[slot] as Dictionary)["id"])
	_steered = true
	return _close(id) == id


func wheel_key() -> String:
	if Pad.active:
		return Pad.word(&"bouwmenu_wiel", "")
	for event: InputEvent in InputMap.action_get_events(&"bouwmenu_wiel"):
		var key := event as InputEventKey
		if key == null:
			continue
		if key.physical_keycode == KEY_NONE:
			return OS.get_keycode_string(key.keycode)
		# What the player's own keyboard prints on that key; without a window
		# there is no keyboard to ask.
		var printed := KEY_NONE if ctx.headless else DisplayServer.keyboard_get_label_from_physical(key.physical_keycode)
		return OS.get_keycode_string(printed if printed != KEY_NONE else key.physical_keycode)
	return ""


func key_of(id: String) -> String:
	var kind := _find_kind(id)
	if not _open or kind.is_empty() or str(kind["group"]) != _shown:
		return ""
	return str(kind["key"])


func debug_text() -> String:
	var all := groups()
	var count := 0
	for group in all:
		count += (group["kinds"] as Array).size()
	var wheel := ""
	if _open:
		wheel = ", wheel open on %s" % (_hover if _hover != "" else "nothing")
	return "buildmenu: %d kinds in %d groups, opens on %s%s" % [count, all.size(), _current(), wheel]


# --- service: the wheel ------------------------------------------------------

func wheel_open() -> bool:
	return _open


func open_wheel() -> bool:
	if _open or _mind_away or _is_dazed() or groups().is_empty():
		return false
	_open = true
	_by_key = false
	_pointer = Vector2.ZERO
	_shown = _current()
	_hover_group = ""
	_hover = ""
	_steered = false
	_stick_out = false
	_opened_at = Clock.now()
	_rest_stroke()
	ctx.bus.emit(&"buildmenu.opened", {"group": _shown})
	return true


## Moves the pointer by `delta`, in wheel units: 1 is the way from the middle
## to the ring of kinds, +x right, +y down.
func steer(delta: Vector2) -> void:
	if not _open:
		return
	_pointer = (_pointer + delta).limit_length(1.0)
	_retarget()


## The stick's way of steering: it points, where the mouse pushes.
func _steer_with_stick() -> void:
	var stick := Input.get_vector(&"bouwmenu_links", &"bouwmenu_rechts", &"bouwmenu_op", &"bouwmenu_neer", 0.0)
	if stick.length() < stick_from:
		_stick_out = false
		return
	if not _stick_out:
		# A new push starts from the middle: it may choose any group.
		_stick_out = true
		_hover_group = ""
	_pointer = stick.limit_length(1.0)
	_retarget()


## Closes the wheel. With `choose` the kind pointed at is taken up. Returns
## the kind that was taken up, or "".
func close_wheel(choose := true) -> String:
	return _close(_hover if choose else "")


## What letting go of the wheel key does: a short tap without steering puts
## away what is in hand, anything else chooses what is pointed at.
func release_wheel() -> String:
	if not _open:
		return ""
	if not _is_tap():
		return close_wheel(true)
	_close("", true)
	pick("")
	return ""


## Letting go now would be a short tap: soon after opening, without steering.
func _is_tap() -> bool:
	return not _steered and Clock.now() - _opened_at < tap_seconds


func _let_go(aimed: Dictionary) -> String:
	if not _open:
		return ""
	if not aimed.is_empty():
		return "take" if bool(aimed["unlocked"]) else "refuse"
	return "put_away" if _is_tap() and selected() != "" else "nothing"


func _close(target: String, tap := false) -> String:
	if not _open:
		return ""
	_open = false
	_by_key = false
	_pointer = Vector2.ZERO
	_hover_group = ""
	_hover = ""
	var picked := target if target != "" and pick(target) else ""
	ctx.bus.emit(&"buildmenu.closed", {"picked": picked, "tap": tap})
	return picked


## Finds what the pointer points at: nothing in the middle, else a group and
## one of its kinds, by direction alone.
func _retarget() -> void:
	var all := groups()
	var distance := _pointer.length()
	if all.is_empty() or distance < dead_zone:
		_hover_group = ""
		_hover = ""
		return
	_steered = true
	var angle := wrapf(atan2(_pointer.x, -_pointer.y), 0.0, TAU)
	var group := _find_group(_hover_group)
	# On the ring of kinds the pointer keeps its group for as far as that
	# group's kinds fan out; anywhere else the part of the wheel under it wins.
	if group.is_empty() or distance < kinds_from or absf(angle_difference(float(group["angle"]), angle)) > _reach(group):
		group = all[wrapi(roundi(angle / (TAU / all.size())), 0, all.size())]
	var kinds: Array = group["kinds"]
	var off := angle_difference(float(group["angle"]), angle)
	var slot := clampi(roundi(off / float(group["step"]) * float(group["turn"]) + (kinds.size() - 1) * 0.5), 0, kinds.size() - 1)
	_hover_group = str(group["id"])
	_shown = _hover_group
	_hover = str((kinds[slot] as Dictionary)["id"])


## How far to either side of its middle a group's kinds are pointed at, in
## radians: its own part of the wheel, or its fan when that is wider.
func _reach(group: Dictionary) -> float:
	return maxf(float(group["half"]), (group["kinds"] as Array).size() * float(group["step"]) * 0.5)


# --- the catalogue -----------------------------------------------------------

func _current() -> String:
	var all := groups()
	for group in all:
		if str(group["id"]) == _group:
			return _group
	return str(all[0]["id"]) if not all.is_empty() else ""


func _find_group(id: String) -> Dictionary:
	if id != "":
		for group in groups():
			if str(group["id"]) == id:
				return group
	return {}


func _find_kind(id: String) -> Dictionary:
	for group in groups():
		for kind: Dictionary in group["kinds"]:
			if str(kind["id"]) == id:
				return kind
	return {}


## Reads the kinds of every source and sorts them into the groups.
func _collect() -> Array[Dictionary]:
	var coins := ctx.coins()
	var progress := ctx.service(&"progress")
	var guild: Variant = progress.team_nodes() if progress != null and progress.has_method("team_nodes") else []
	var listed: Array[Bouwgroep] = []
	var sorted := {}  # group id -> Array of kinds
	for group in wheel_groups:
		if group != null and not sorted.has(group.id):
			listed.append(group)
			sorted[group.id] = []
	var rest: Array = []
	for source in SOURCES:
		var service := ctx.service(source)
		if service == null or not service.has_method("kinds") or not service.has_method("select"):
			continue
		var found: Variant = service.kinds()
		if not (found is Array):
			continue
		for entry: Variant in found:
			if not (entry is Dictionary) or str(entry.get("id", "")) == "":
				continue
			var kind: Dictionary = (entry as Dictionary).duplicate()
			kind["source"] = String(source)
			kind["unlocked"] = bool(kind.get("unlocked", true))
			kind["affordable"] = coins >= int(kind.get("cost", 0))
			kind["unlock"] = "" if kind["unlocked"] else _unlock_text(str(kind["id"]), guild)
			var category := StringName(str(kind.get("category", "")))
			if sorted.has(category):
				(sorted[category] as Array).append(kind)
			else:
				rest.append(kind)
				_warn_once(str(kind["id"]), category)
	if not rest.is_empty():
		var other := rest_group
		if other == null:
			other = Bouwgroep.new()
			other.id = &"overig"
			other.label = "Overig"
		if not sorted.has(other.id):
			listed.append(other)
			sorted[other.id] = []
		(sorted[other.id] as Array).append_array(rest)
	var out: Array[Dictionary] = []
	for group in listed:
		if not (sorted[group.id] as Array).is_empty():
			out.append({"id": String(group.id), "label": group.label, "icon": group.icon, "kinds": sorted[group.id]})
	var part := TAU / maxi(out.size(), 1)
	for index in out.size():
		var group := out[index]
		var kinds: Array = group["kinds"]
		var step := clampf(part / kinds.size(), deg_to_rad(kind_step_deg), deg_to_rad(maxf(kind_step_max_deg, kind_step_deg)))
		var angle := index * part
		# Following the clock reads left to right over the top and top to
		# bottom down the right; on the bottom and the left it reads backward.
		var turn := -1 if angle > deg_to_rad(135.0) + 0.001 and angle < deg_to_rad(315.0) + 0.001 else 1
		group["angle"] = angle
		group["half"] = part * 0.5
		group["step"] = step
		group["turn"] = turn
		for slot in kinds.size():
			var kind: Dictionary = kinds[slot]
			kind["group"] = group["id"]
			kind["key"] = str(slot + 1) if slot < SLOT_KEYS else ""
			kind["angle"] = wrapf(angle + turn * (slot - (kinds.size() - 1) * 0.5) * step, 0.0, TAU)
	return out


## How the guild unlocks this kind, short enough for a card: the price of
## the node of progress.team_nodes() that unlocks it, or "" when none does.
func _unlock_text(id: String, guild: Variant) -> String:
	if guild is Array:
		for node: Variant in guild:
			if node is Dictionary and (str(node.get("unlocks", "")) == id or id in node.get("unlocks_more", [])):
				var cost := int(node.get("cost", 0))
				return "Gilde, %d %s" % [cost, "punt" if cost == 1 else "punten"]
	return ""


func _warn_once(id: String, category: StringName) -> void:
	if _warned.has(id):
		return
	_warned[id] = true
	var other := String(rest_group.id) if rest_group != null else "overig"
	push_warning("[bouwmenu] kind '%s' has category '%s', which no group of the wheel has; it is listed under '%s'" % [id, category, other])


## The wheel opens on the group of a kind taken up by any way.
## Dazed: whatever was in hand falls out of it, and the wheel is gone.
func _on_dazed(data: Dictionary) -> void:
	if int(data.get("peer", 0)) == ctx.net.local_id():
		_put_all_away()


func _on_mind(data: Dictionary) -> void:
	_mind_away = data["away"]
	if _mind_away:
		_put_all_away()


func _put_all_away() -> void:
	close_wheel(false)
	if selected() != "":
		pick("")


func _is_dazed() -> bool:
	var kolvers := ctx.service(&"kolvers")
	return kolvers != null and kolvers.has_method("dazed_left") and float(kolvers.dazed_left(ctx.net.local_id())) > 0.0


func _on_mode(data: Dictionary) -> void:
	var kind := _find_kind(str(data.get("kind", "")))
	if not kind.is_empty():
		_group = str(kind["group"])


## Puts down a stroke that is being wound up: the hands are needed.
func _rest_stroke() -> void:
	var stroke := ctx.service(&"stroke")
	if stroke != null and stroke.has_method("cancel"):
		stroke.cancel()


# --- input -------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if ctx == null or ctx.headless:
		return
	var button := event as InputEventMouseButton
	if button != null and not _open and _swallow.has(button.button_index):
		_swallow.erase(button.button_index)
		if not button.pressed:
			get_viewport().set_input_as_handled()
			return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if _open:
		_wheel_input(event)
	elif not _mind_away and event.is_action_pressed(&"bouwmenu_wiel"):
		_by_key = open_wheel()
		get_viewport().set_input_as_handled()


## With the wheel open every mouse event and every key press is the wheel's.
## Key releases pass: nothing acts on them, and walking reads the keys itself.
func _wheel_input(event: InputEvent) -> void:
	if event.is_action_released(&"bouwmenu_wiel"):
		release_wheel()
	elif event is InputEventMouseMotion:
		steer((event as InputEventMouseMotion).screen_relative / maxf(steer_pixels, 1.0))
	elif event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if not button.pressed:
			_swallow.erase(button.button_index)
		else:
			_swallow[button.button_index] = true
			if button.button_index == MOUSE_BUTTON_LEFT:
				close_wheel(true)
			elif button.button_index == MOUSE_BUTTON_RIGHT:
				close_wheel(false)
	elif event is InputEventKey and event.is_pressed():
		if event.is_action_pressed(&"ui_cancel"):
			close_wheel(false)
		else:
			var slot := _slot_pressed(event)
			if slot >= 0:
				pick_slot(slot)
	elif event is InputEventJoypadButton and event.is_pressed():
		if event.button_index == Pad.TRIGGER_RIGHT:
			close_wheel(true)
		elif event.button_index == Pad.TRIGGER_LEFT or event.is_action_pressed(&"ui_cancel"):
			close_wheel(false)
	else:
		return
	get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	# The key or the captured mouse can go without a release reaching us: the
	# book opens, the window loses focus.
	if _open and _by_key and (Input.mouse_mode != Input.MOUSE_MODE_CAPTURED or not Input.is_action_pressed(&"bouwmenu_wiel")):
		close_wheel(false)
	if _open and _by_key and Pad.active:
		_steer_with_stick()


func _slot_action(slot: int) -> StringName:
	return StringName("bouwmenu_%d" % (slot + 1))


## The slot whose number key this event presses, or -1.
func _slot_pressed(event: InputEvent) -> int:
	if event is InputEventKey:
		for slot in SLOT_KEYS:
			if event.is_action_pressed(_slot_action(slot)):
				return slot
	return -1
