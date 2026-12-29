extends "res://core/module.gd"
## The match director of a defence: waves of spirits, the lives they are after,
## winning, losing and starting over. Its brother for an attack is bestorming.
##
## A match goes: wacht (no clock; build, then someone begins) -> vloed (a wave
## comes in) -> eb (a clock to build before the next wave; calling the flood
## early pays a little for every second saved) -> vloed -> ... After the last
## wave: gewonnen. No lives left: verloren, and the spirits still out are
## cleared. Starting over puts everyone back in wacht with all lives.
##
## The waves are resources in `waves`: each a list of files of spirits
## (kind, count, gap, delay, lane), edited in the inspector.
##
## The rules of all this are in the core: slarp/golven/golven.slarp (class
## SlarpWaves, `_core`). This script tells it the numbers of the editor, what
## players ask and what becomes of the spirits, and does what its events say.
##
## Uses services "mobs" (spawn, kinds, ids, clear; without it the director
## warns once and waits), "kolvers" (kolver_count), "arena" (markers
## "have"), "treasury" (add) and "campaign" (hardness(): how tough the players
## asked for).
##
## Service "waves":
##   phase() -> StringName           &"wacht" | &"eb" | &"vloed" | &"gewonnen" | &"verloren"
##   wave() -> int                   1-based: running, or in wacht/eb the next
##   wave_count() -> int
##   wave_label(index = 0) -> String the label of that wave (0: of wave())
##   seconds_left() -> float         eb: until the flood. Otherwise 0.
##   preview() -> Array[Dictionary]  [{kind, count}] of the next wave, scaled
##                                   for the players there are now
##   lives() -> int, lives_max() -> int
##   lives_words() -> {one, many, icon}   what is kept here, from the Have
##   kind() -> StringName            &"verdediging": waves come and are held off
##   targets() -> Array[Dictionary]  what is to be broken: nothing here; see
##                                   the bestorming module
##   request_next()                  any peer: begin, or call the flood early
##   request_restart()               any peer: start over (gewonnen/verloren)
## Bus: emits "waves.phase" {phase, wave, of, seconds}, "waves.cleared"
##   {wave, of, flawless}, "waves.lost" {left, max, lost, pos} and
##   "match.reset" {} on every peer. Reacts to "mob.died", "mob.leaked" (host)
##   and "arena.loaded".
## Net: events "golven:ask" (to host), "golven:state", "golven:cleared",
##   "golven:lost", "golven:reset" (host to all). A late joiner is sent the
##   state when it has loaded.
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
## What the core tells: one of these and five numbers.
enum Event { STATE, SPAWN, PAY, CLEARED, LIFE_LOST, SWEEP, RESET }
const EVENT_WIDTH := 6

## The waves of the match, in order.
@export var waves: Array[Golf] = []:
	set(value):
		waves = value
		_tell_waves()
## Seconds to build between one wave and the next.
@export_range(1.0, 300.0, 0.5) var eb_seconds := 25.0
## Lives when the level has no Have marker.
@export_range(1, 200) var lives_fallback := 20
## How tough every spirit of the match is, on top of each wave's own
## `hp_scale`: the one knob to make the whole match harder or easier.
@export_range(0.1, 10.0, 0.05) var difficulty := 1.0

@export_group("Rewards")
## Duiten for beating a wave: this, plus `wave_bonus_per_wave` times its number.
@export var wave_bonus_base := 25
@export var wave_bonus_per_wave := 5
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

var _core := Kern.make(&"SlarpWaves")
var _kinds: Array[String] = []         # the core knows a kind by its index
var _announced := false
var _told_phase: StringName = &""      # the phase and wave last told on the bus
var _told_wave := 0

# host only
var _prune_elapsed := 0.0
var _warned: Dictionary = {}           # what was warned about -> true


func _module_setup() -> void:
	InputUtil.ensure_key(&"golven_next", KEY_G)
	InputUtil.ensure_pad(&"golven_next", JOY_BUTTON_Y)
	ctx.net.on_event(&"golven:ask", _host_on_ask)
	ctx.net.on_event(&"golven:state", _on_state)
	ctx.net.on_event(&"golven:cleared", _on_cleared)
	ctx.net.on_event(&"golven:lost", _on_lost)
	ctx.net.on_event(&"golven:reset", _on_reset)
	ctx.bus.on(&"mob.died", _host_on_died)
	ctx.bus.on(&"mob.leaked", _host_on_leaked)
	ctx.bus.on(&"arena.loaded", _on_arena_loaded)
	ctx.provide(&"waves", self)
	_tell_rules()
	_tell_waves()
	_core.set_lives(_marker_lives())


func _module_start() -> void:
	if not ctx.net.is_host():
		return
	ctx.net.peer_joined.connect(_host_on_joined)
	if ctx.args.has("golven-difficulty"):
		difficulty = float(str(ctx.args["golven-difficulty"]))
	ctx.net.broadcast(&"golven:state", _core.state())
	if ctx.args.has("golven-auto"):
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


func wave_count() -> int:
	return waves.size()


func wave_label(index: int = 0) -> String:
	var number := wave() if index <= 0 else index
	if number < 1 or number > waves.size() or waves[number - 1] == null:
		return ""
	return waves[number - 1].label


func seconds_left() -> float:
	return _core.seconds()


func preview() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var pairs: PackedFloat64Array = _core.preview(_players())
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


func kind() -> StringName:
	return &"verdediging"


func targets() -> Array[Dictionary]:
	return []


func request_next() -> void:
	ctx.net.send_to_host(&"golven:ask", "next")


func request_restart() -> void:
	ctx.net.send_to_host(&"golven:ask", "restart")


func debug_text() -> String:
	var text := "golven: %s %d/%d, lives %d/%d" % [phase(), wave(), waves.size(), lives(), lives_max()]
	if phase() == EB:
		text += ", %.0f s" % seconds_left()
	elif phase() == VLOED and ctx.net.is_host():
		text += ", %d out, %d to come" % [_core.out(), _core.to_come()]
	return text


# --- input for the core ----------------------------------------------------

func _tell_rules() -> void:
	_core.set_rules(Kern.row(self, Kern.names(_core.rule_names())))


func _tell_waves() -> void:
	_core.forget_waves()
	var names := Kern.names(_core.group_names())
	for golf in waves:
		var rows := PackedFloat64Array()
		for group in golf.groups if golf != null else []:
			if group == null:
				continue
			if not _kinds.has(group.kind):
				_kinds.append(group.kind)
			rows.append_array(Kern.row({"kind": _kinds.find(group.kind), "count": group.count,
					"interval": group.interval, "delay": group.delay, "lane": group.lane}, names))
		_core.add_wave(golf.hp_scale if golf != null else 1.0, rows)


# --- host: the match -------------------------------------------------------

func _host_on_ask(_sender: int, data: Variant) -> void:
	if str(data) == "restart":
		_host_act(_core.restart(_marker_lives()))
	elif str(data) == "next" and _host_mobs() != null:
		if waves.is_empty():
			_warn_once("waves", "[golven] no waves to send")
		_host_act(_core.next(_players(), _asked_hardness()))


func _process(delta: float) -> void:
	if ctx == null:
		return
	_tell_rules()
	if not ctx.net.is_host():
		_core.wait(delta)
		return
	var mobs := _host_mobs()
	if mobs == null:
		return
	_prune_elapsed += delta
	if _prune_elapsed >= 1.0:
		_prune_elapsed = 0.0
		# In case an event was missed.
		if mobs.has_method("ids"):
			_core.keep(PackedFloat64Array(mobs.ids()))
	_host_act(_core.step(delta, _players(), _asked_hardness()))


## Does what the core says, in order.
func _host_act(events: PackedFloat64Array) -> void:
	for at in range(0, events.size(), EVENT_WIDTH):
		match int(events[at]):
			Event.STATE:
				ctx.net.broadcast(&"golven:state", events.slice(at + 1, at + EVENT_WIDTH))
			Event.SPAWN:
				_host_spawn(_kinds[int(events[at + 1])], int(events[at + 2]), events[at + 3])
			Event.PAY:
				_pay(int(events[at + 1]), &"vroeg" if events[at + 2] > 0.0 else &"golf")
			Event.CLEARED:
				ctx.net.broadcast(&"golven:cleared",
						{"wave": int(events[at + 1]), "of": int(events[at + 2]), "flawless": events[at + 3] > 0.0})
			Event.LIFE_LOST:
				var left := int(events[at + 1])
				ctx.net.broadcast(&"golven:lost",
						{"left": left, "max": int(events[at + 2]), "lost": int(events[at + 3]), "pos": _item_position(left)})
			Event.SWEEP:
				var mobs := ctx.service(&"mobs")
				if mobs != null and mobs.has_method("clear"):
					mobs.clear()
			Event.RESET:
				ctx.net.broadcast(&"golven:reset", {})


func _host_spawn(kind: String, lane: int, hp: float) -> void:
	var mobs := _host_mobs()
	if mobs == null:
		return
	var id: int = mobs.spawn(kind, lane, hp)
	if id >= 0:
		_core.born(id)
	elif mobs.has_method("kinds") and not mobs.kinds().has(kind):
		_warn_once("kind:" + kind, "[golven] the mobs service knows no '%s'" % kind)


## Null, with one warning, when there is nothing to spawn with.
func _host_mobs() -> Object:
	var mobs := ctx.service(&"mobs")
	if mobs == null or not mobs.has_method("spawn"):
		_warn_once("mobs", "[golven] no mobs service: the waves wait")
		return null
	return mobs


func _host_on_died(data: Dictionary) -> void:
	if ctx.net.is_host():
		_core.died(int(data.get("id", -1)))


func _host_on_leaked(data: Dictionary) -> void:
	if ctx.net.is_host():
		_host_act(_core.leaked(int(data.get("id", -1)), int(data.get("steals", 1))))


func _host_on_joined(peer_id: int) -> void:
	ctx.net.send_to(peer_id, &"golven:state", _core.state())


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
			"phase": phase(), "wave": wave(), "of": waves.size(), "seconds": seconds_left(),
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
		ctx.net.broadcast(&"golven:state", _core.state())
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


func _marker() -> Node:
	var arena := ctx.service(&"arena")
	if arena == null or not arena.has_method("markers"):
		return null
	var found: Array = arena.markers(&"have")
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
