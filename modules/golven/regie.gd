@abstract
extends "res://core/module.gd"
## A match director: the course of a match, whoever comes to whom. Lives,
## phases, the clock, calling the next early, winning, losing and starting over.
## A ruleset has one of its two children: golven, a defence, or bestorming, an
## attack. Both are the service "waves", so everything that follows a match (the
## screen, the music, classes, the campaign) follows either.
##
## The rules are in the core: slarp/regie/ (`_core`). This script tells it the
## numbers of the editor, who play, what players ask and what becomes of the
## spirits, and does what its events say.
##
## Uses services "mobs" (spawn, kinds, clear; without it the director warns once
## and waits), "kolvers" (kolver_count), "arena" (markers "have"), "treasury"
## (add) and "campaign" (hardness(): how tough the players asked for).
##
## Service "waves":
##   phase() -> StringName           &"wacht" | &"eb" | &"vloed" | &"gewonnen" | &"verloren"
##   wave() -> int                   1-based: running, or in wacht/eb the next
##   wave_count() -> int
##   wave_label(index = 0) -> String the label of that wave (0: of wave())
##   seconds_left() -> float         eb: until the flood. Otherwise 0.
##   preview() -> Array[Dictionary]  [{kind, count}] of what comes next, scaled
##                                   for the players there are now
##   lives() -> int, lives_max() -> int
##   lives_words() -> {one, many, icon}   what is kept here, from the Have
##   kind() -> StringName            &"verdediging" (waves come and are held off)
##                                   or &"bestorming"
##   targets() -> Array[Dictionary]  what is to be broken; see bestorming
##   request_next()                  any peer: begin, or call the flood early
##   request_restart()               any peer: start over (gewonnen/verloren)
## Bus: emits "waves.phase" {phase, wave, of, seconds}, "waves.cleared"
##   {wave, of, flawless}, "waves.lost" {left, max, lost, pos} and
##   "match.reset" {} on every peer. Reacts to "mob.died", "mob.leaked" (host)
##   and "arena.loaded".
## Net: events "waves:ask" (to host), "waves:state", "waves:cleared",
##   "waves:lost", "waves:reset" (host to all). A late joiner is sent the state
##   when it has loaded.
## Input: G (golven_next) begins or calls the flood early; after the match
##   it starts over.
## Command line: --golven-auto begins at once (for tests);
##   --golven-difficulty=F overrides `difficulty` (for balancing).

const InputUtil = preload("res://core/input_util.gd")

const WACHT := &"wacht"
const EB := &"eb"
const VLOED := &"vloed"
const GEWONNEN := &"gewonnen"
const VERLOREN := &"verloren"
## In the order of the core.
const PHASES: Array[StringName] = [WACHT, EB, VLOED, GEWONNEN, VERLOREN]
## What the core tells: one of these and three numbers.
enum Event { STATE, SPAWN, PAY, CLEARED, LIFE_LOST, SWEEP, RESET, STAND, SLEEPERS, SHIELD, BROKEN }
const EVENT_WIDTH := 4

@export_group("Match")
## Lives when the level has no Have marker.
@export_range(1, 200) var lives_fallback := 20
## How tough every spirit of the match is, on top of each wave's own
## `hp_scale`: the one knob to make the whole match harder or easier.
@export_range(0.1, 10.0, 0.05) var difficulty := 1.0
## Duiten for every second of eb left when someone calls the flood early.
@export_range(0.0, 20.0, 0.1) var early_bonus_per_second := 1.0

@export_group("More players")
## Every kolver past the first brings this share of each file again
## (0.5: two kolvers face one and a half times as many spirits).
@export_range(0.0, 2.0, 0.05) var count_per_extra_player := 0.45
## Every kolver past the first makes each spirit this much tougher.
@export_range(0.0, 2.0, 0.05) var hp_per_extra_player := 0.15
## Never scale for more kolvers than this.
@export_range(1, 12) var max_players_scaled := 6

var _core := Kern.make(_part())
var _kinds: Array[String] = []         # the core knows a kind by its index
var _announced := false
var _told_phase: StringName = &""      # the phase and wave last told on the bus
var _told_wave := 0
var _warned: Dictionary = {}           # host: what was warned about -> true


# --- what a director says for itself ---------------------------------------

## Its class in the core.
@abstract func _part() -> StringName
@abstract func kind() -> StringName
@abstract func wave_count() -> int
@abstract func wave_label(index: int = 0) -> String
@abstract func targets() -> Array[Dictionary]
## The waves the core has to know, in its order.
@abstract func _waves() -> Array[Golf]
## What the purse calls the pay for a wave.
@abstract func _prize() -> StringName
## Host: lets time go by and gives the events of it.
@abstract func _host_step(delta: float, mobs: Object) -> PackedFloat64Array


## Host: this spirit came.
func _host_born(_id: int) -> void:
	pass


## Host: does an event that only this director has.
func _host_do(_what: Event, _a: float, _b: float, _c: float) -> void:
	pass


# --- match -----------------------------------------------------------------

func _module_setup() -> void:
	InputUtil.ensure_key(&"golven_next", KEY_G)
	InputUtil.ensure_pad(&"golven_next", JOY_BUTTON_Y)
	ctx.net.on_event(&"waves:ask", _host_on_ask)
	ctx.net.on_event(&"waves:state", _on_state)
	ctx.net.on_event(&"waves:cleared", _on_cleared)
	ctx.net.on_event(&"waves:lost", _on_lost)
	ctx.net.on_event(&"waves:reset", _on_reset)
	ctx.bus.on(&"mob.died", _host_on_died)
	ctx.bus.on(&"mob.leaked", _host_on_leaked)
	ctx.bus.on(&"arena.loaded", _on_arena_loaded)
	ctx.provide(&"waves", self)
	_tell_numbers()
	_tell_waves()
	_core.set_lives(_marker_lives())


func _module_start() -> void:
	if not ctx.net.is_host():
		return
	ctx.net.peer_joined.connect(_host_on_joined)
	if ctx.args.has("golven-difficulty"):
		difficulty = float(str(ctx.args["golven-difficulty"]))
	ctx.net.broadcast(&"waves:state", _core.state())
	if ctx.args.has("golven-auto"):
		await get_tree().physics_frame
		await get_tree().physics_frame
		request_next()


func _module_teardown() -> void:
	if ctx.net.peer_joined.is_connected(_host_on_joined):
		ctx.net.peer_joined.disconnect(_host_on_joined)


# --- service ---------------------------------------------------------------

func phase() -> StringName:
	return PHASES[_core.phase()]


func wave() -> int:
	return _core.wave()


func seconds_left() -> float:
	return _core.seconds()


func preview() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var pairs: PackedFloat64Array = _core.preview()
	for at in range(0, pairs.size(), 2):
		out.append({"kind": _kinds[int(pairs[at])], "count": int(pairs[at + 1])})
	return out


func lives() -> int:
	return _core.lives()


func lives_max() -> int:
	return _core.lives_max()


func lives_words() -> Dictionary:
	var marker := _marker()
	if marker == null or not ("many" in marker):
		return {"one": "leven", "many": "levens", "icon": ""}
	return {"one": str(marker.get("one")), "many": str(marker.get("many")), "icon": str(marker.get("icon"))}


func request_next() -> void:
	ctx.net.send_to_host(&"waves:ask", "next")


func request_restart() -> void:
	ctx.net.send_to_host(&"waves:ask", "restart")


func debug_text() -> String:
	return "%s: %s %d/%d, lives %d/%d, %.0f s, %d to come" % [
		kind(), phase(), wave(), wave_count(), lives(), lives_max(), seconds_left(), _core.to_come()]


# --- input for the core ----------------------------------------------------

func _tell_numbers() -> void:
	_core.set_rules(Kern.row(self, _core.rule_names()))
	_core.set_pace(Kern.row(self, _core.pace_names()))
	_core.set_players(_players(), _asked_hardness())


func _tell_waves() -> void:
	_core.forget_waves()
	for golf in _waves():
		var rows := PackedFloat64Array()
		for group in golf.groups if golf != null else []:
			if group == null:
				continue
			if not _kinds.has(group.kind):
				_kinds.append(group.kind)
			rows.append_array(Kern.row({"kind": _kinds.find(group.kind), "count": group.count,
					"interval": group.interval, "delay": group.delay, "lane": group.lane}, _core.group_names()))
		_core.add_wave(golf.hp_scale if golf != null else 1.0, rows)


# --- host: the match -------------------------------------------------------

func _host_on_ask(_sender: int, data: Variant) -> void:
	if str(data) == "restart":
		_host_act(_core.restart(_marker_lives()))
	elif str(data) == "next" and _host_mobs() != null:
		if _waves().is_empty():
			_warn_once("waves", "[%s] no waves to send" % kind())
		_host_act(_core.next())


func _physics_process(delta: float) -> void:
	if ctx == null:
		return
	_tell_numbers()
	if not ctx.net.is_host():
		_core.wait(delta)
		return
	var mobs := _host_mobs()
	if mobs != null:
		_host_act(_host_step(delta, mobs))


## Does what the core says, in order.
func _host_act(events: PackedFloat64Array) -> void:
	for at in range(0, events.size(), EVENT_WIDTH):
		var what := int(events[at]) as Event
		var a := events[at + 1]
		var b := events[at + 2]
		var c := events[at + 3]
		match what:
			Event.STATE:
				ctx.net.broadcast(&"waves:state", _core.state())
			Event.SPAWN:
				_host_spawn(_kinds[int(a)], int(b), c)
			Event.PAY:
				_pay(int(a), &"vroeg" if b > 0.0 else _prize())
			Event.CLEARED:
				ctx.net.broadcast(&"waves:cleared", {"wave": int(a), "of": int(b), "flawless": c > 0.0})
			Event.LIFE_LOST:
				ctx.net.broadcast(&"waves:lost",
						{"left": int(a), "max": int(b), "lost": int(c), "pos": _item_position(int(a))})
			Event.SWEEP:
				var mobs := ctx.service(&"mobs")
				if mobs != null and mobs.has_method("clear"):
					mobs.clear()
			Event.RESET:
				ctx.net.broadcast(&"waves:reset", {})
			_:
				_host_do(what, a, b, c)


func _host_spawn(kind_id: String, lane: int, hp: float) -> void:
	var mobs := _host_mobs()
	if mobs == null:
		return
	var id: int = mobs.spawn(kind_id, lane, hp)
	if id >= 0:
		_host_born(id)
	elif mobs.has_method("kinds") and not mobs.kinds().has(kind_id):
		_warn_once("kind:" + kind_id, "[%s] the mobs service knows no '%s'" % [kind(), kind_id])


## Null, with one warning, when there is nothing to spawn with.
func _host_mobs() -> Object:
	var mobs := ctx.service(&"mobs")
	if mobs == null or not mobs.has_method("spawn"):
		_warn_once("mobs", "[%s] no mobs service: the match waits" % kind())
		return null
	return mobs


func _host_on_died(data: Dictionary) -> void:
	if ctx.net.is_host():
		_host_act(_core.died(int(data.get("id", -1))))


func _host_on_leaked(data: Dictionary) -> void:
	if ctx.net.is_host():
		_host_act(_core.leaked(int(data.get("id", -1)), int(data.get("steals", 1))))


func _host_on_joined(peer_id: int) -> void:
	ctx.net.send_to(peer_id, &"waves:state", _core.state())


func _pay(amount: int, reason: StringName) -> void:
	var treasury := ctx.service(&"treasury")
	if treasury != null and treasury.has_method("add"):
		treasury.add(amount, reason)


# --- every peer ------------------------------------------------------------

func _on_state(_sender: int, payload: Variant) -> void:
	if not ctx.net.is_host():
		_core.receive(payload)
	# What was changed in the inspector counts from the next wave.
	_tell_waves()
	_show_left()
	_announced = true
	if phase() != _told_phase or wave() != _told_wave:
		_told_phase = phase()
		_told_wave = wave()
		ctx.bus.emit(&"waves.phase", {
			"phase": phase(), "wave": wave(), "of": wave_count(), "seconds": seconds_left(),
		})


func _on_cleared(_sender: int, payload: Variant) -> void:
	ctx.bus.emit(&"waves.cleared", payload as Dictionary)


func _on_lost(_sender: int, payload: Variant) -> void:
	var data: Dictionary = payload
	if not ctx.net.is_host():
		_core.take_lives(data["left"])
	_show_left()
	ctx.bus.emit(&"waves.lost", data)


func _on_reset(_sender: int, _payload: Variant) -> void:
	ctx.bus.emit(&"match.reset", {})


func _on_arena_loaded(_data: Dictionary) -> void:
	if ctx.net.is_host() and _core.set_lives(_marker_lives()) and _announced:
		ctx.net.broadcast(&"waves:state", _core.state())
	_show_left()


func _unhandled_input(event: InputEvent) -> void:
	if ctx == null or ctx.headless or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if event.is_action_pressed(&"golven_next") and not event.is_echo():
		if phase() == GEWONNEN or phase() == VERLOREN:
			request_restart()
		else:
			request_next()


# --- helpers ---------------------------------------------------------------

## How tough the players asked for it, at the map table of the hub.
func _asked_hardness() -> float:
	var campaign := ctx.service(&"campaign")
	return float(campaign.hardness()) if campaign != null and campaign.has_method("hardness") else 1.0


func _players() -> int:
	var kolvers := ctx.service(&"kolvers")
	return int(kolvers.kolver_count()) if kolvers != null and kolvers.has_method("kolver_count") else 1


func _markers(group: StringName) -> Array:
	var arena := ctx.service(&"arena")
	return arena.markers(group) if arena != null and arena.has_method("markers") else []


func _marker() -> Node:
	var found := _markers(&"have")
	return found[0] if not found.is_empty() else null


func _marker_lives() -> int:
	var marker := _marker()
	if marker != null and "lives" in marker:
		return maxi(int(marker.get("lives")), 1)
	return lives_fallback


func _show_left() -> void:
	var marker := _marker()
	if marker != null and marker.has_method("show_left"):
		marker.show_left(lives())


func _item_position(index: int) -> Variant:
	var marker := _marker()
	if marker != null and marker.has_method("item_position"):
		return marker.item_position(index)
	if marker is Node3D:
		return (marker as Node3D).global_position
	return null


func _warn_once(key: String, message: String) -> void:
	if _warned.has(key):
		return
	_warned[key] = true
	push_warning(message)
