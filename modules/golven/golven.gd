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

## The waves of the match, in order.
@export var waves: Array[Golf] = []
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

var _phase: StringName = WACHT
var _wave := 1
var _seconds := 0.0
var _lives := 20
var _lives_max := 20
var _announced := false
var _told_phase: StringName = &""  # the phase and wave last told on the bus
var _told_wave := 0

# host only
var _clock := 0.0
var _schedule: Array[Dictionary] = []  # {at, kind, lane, hp}, soonest first
var _alive: Dictionary = {}            # mob id -> true, for this wave
var _flawless := true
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
	_lives_max = _marker_lives()
	_lives = _lives_max


func _module_start() -> void:
	if not ctx.net.is_host():
		return
	ctx.net.peer_joined.connect(_host_on_joined)
	if ctx.args.has("golven-difficulty"):
		difficulty = float(str(ctx.args["golven-difficulty"]))
	_host_broadcast_state()
	if ctx.args.has("golven-auto"):
		await get_tree().physics_frame
		request_next()


func _module_teardown() -> void:
	if ctx.net.peer_joined.is_connected(_host_on_joined):
		ctx.net.peer_joined.disconnect(_host_on_joined)


# --- service ---------------------------------------------------------------

func phase() -> StringName:
	return _phase


func wave() -> int:
	return _wave


func wave_count() -> int:
	return waves.size()


func wave_label(index: int = 0) -> String:
	var number := _wave if index <= 0 else index
	if number < 1 or number > waves.size() or waves[number - 1] == null:
		return ""
	return waves[number - 1].label


func seconds_left() -> float:
	return maxf(_seconds, 0.0) if _phase == EB else 0.0


func preview() -> Array[Dictionary]:
	var next := _wave + 1 if _phase == VLOED else _wave
	if _phase == GEWONNEN or _phase == VERLOREN:
		next = 1
	var out: Array[Dictionary] = []
	if next < 1 or next > waves.size() or waves[next - 1] == null:
		return out
	var players := _players()
	var order: Array[String] = []
	var by_kind: Dictionary = {}
	for group in waves[next - 1].groups:
		if group == null:
			continue
		if not by_kind.has(group.kind):
			order.append(group.kind)
			by_kind[group.kind] = 0
		by_kind[group.kind] += _scaled_count(group.count, players)
	for kind in order:
		out.append({"kind": kind, "count": by_kind[kind]})
	return out


func lives() -> int:
	return _lives


func lives_max() -> int:
	return _lives_max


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
	var text := "golven: %s %d/%d, lives %d/%d" % [_phase, _wave, waves.size(), _lives, _lives_max]
	if _phase == EB:
		text += ", %.0f s" % _seconds
	elif _phase == VLOED and ctx.net.is_host():
		text += ", %d out, %d to come" % [_alive.size(), _schedule.size()]
	return text


# --- host: the match -------------------------------------------------------

func _host_on_ask(_sender: int, data: Variant) -> void:
	var what := str(data)
	if what == "next":
		if _phase == WACHT:
			_host_begin_flood()
		elif _phase == EB:
			var bonus := roundi(maxf(_seconds, 0.0) * early_bonus_per_second)
			if _host_begin_flood() and bonus > 0:
				_pay(bonus, &"vroeg")
	elif what == "restart":
		if _phase == GEWONNEN or _phase == VERLOREN:
			_host_restart()


## Returns false, and changes nothing, when there is nothing to spawn with.
func _host_begin_flood() -> bool:
	var mobs := ctx.service(&"mobs")
	if mobs == null or not mobs.has_method("spawn"):
		_warn_once("mobs", "[golven] no mobs service: the waves wait")
		return false
	if _wave < 1 or _wave > waves.size():
		_warn_once("waves", "[golven] no wave %d to send" % _wave)
		return false
	var known: Array = []
	if mobs.has_method("kinds"):
		known = mobs.kinds()
	var players := _players()
	var hp := difficulty * _asked_hardness() * (1.0 + hp_per_extra_player * float(players - 1))
	_schedule.clear()
	var golf := waves[_wave - 1]
	if golf != null:
		hp *= golf.hp_scale
		for group in golf.groups:
			if group == null:
				continue
			if not known.is_empty() and not known.has(group.kind):
				_warn_once("kind:" + group.kind, "[golven] the mobs service knows no '%s'" % group.kind)
				continue
			for index in _scaled_count(group.count, players):
				_schedule.append({
					"at": group.delay + group.interval * index,
					"kind": group.kind, "lane": group.lane, "hp": hp,
				})
	_schedule.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["at"] < b["at"])
	_alive.clear()
	_clock = 0.0
	_flawless = true
	_phase = VLOED
	_seconds = 0.0
	_host_broadcast_state()
	return true


func _process(delta: float) -> void:
	if ctx == null:
		return
	if _phase == EB:
		_seconds -= delta
	if not ctx.net.is_host():
		return
	if _phase == EB and _seconds <= 0.0:
		_host_begin_flood()
	elif _phase == VLOED:
		_host_flood(delta)


func _host_flood(delta: float) -> void:
	_clock += delta
	var mobs := ctx.service(&"mobs")
	while not _schedule.is_empty() and _schedule[0]["at"] <= _clock:
		var next: Dictionary = _schedule.pop_front()
		if mobs == null:
			continue
		var id: int = mobs.spawn(next["kind"], next["lane"], next["hp"])
		if id >= 0:
			_alive[id] = true
	_prune_elapsed += delta
	if _prune_elapsed >= 1.0:
		_prune_elapsed = 0.0
		_host_prune(mobs)
	if _schedule.is_empty() and _alive.is_empty():
		_host_wave_cleared()


## Forget spirits the mobs service no longer has, in case an event was missed.
func _host_prune(mobs: Object) -> void:
	if mobs == null:
		_alive.clear()
		return
	if not mobs.has_method("ids"):
		return
	var still: Array = mobs.ids()
	for id: int in _alive.keys():
		if not still.has(id):
			_alive.erase(id)


func _host_wave_cleared() -> void:
	var cleared := _wave
	_pay(wave_bonus_base + wave_bonus_per_wave * cleared, &"golf")
	ctx.net.broadcast(&"golven:cleared", {"wave": cleared, "of": waves.size(), "flawless": _flawless})
	if cleared >= waves.size():
		_phase = GEWONNEN
		_seconds = 0.0
	else:
		_wave = cleared + 1
		_phase = EB
		_seconds = eb_seconds
	_host_broadcast_state()


func _host_on_died(data: Dictionary) -> void:
	if ctx.net.is_host():
		_alive.erase(int(data.get("id", -1)))


func _host_on_leaked(data: Dictionary) -> void:
	if not ctx.net.is_host():
		return
	_alive.erase(int(data.get("id", -1)))
	if _phase == GEWONNEN or _phase == VERLOREN or _phase == WACHT:
		return
	var steals := maxi(int(data.get("steals", 1)), 0)
	if steals == 0:
		return
	_flawless = false
	var left := maxi(_lives - steals, 0)
	var lost := _lives - left
	ctx.net.broadcast(&"golven:lost", {
		"left": left, "max": _lives_max, "lost": lost, "pos": _item_position(left),
	})
	if left == 0:
		_host_lose()


func _host_lose() -> void:
	_schedule.clear()
	_alive.clear()
	var mobs := ctx.service(&"mobs")
	if mobs != null and mobs.has_method("clear"):
		mobs.clear()
	_phase = VERLOREN
	_seconds = 0.0
	_host_broadcast_state()


func _host_restart() -> void:
	_schedule.clear()
	_alive.clear()
	ctx.net.broadcast(&"golven:reset", {})
	_lives_max = _marker_lives()
	_lives = _lives_max
	_wave = 1
	_phase = WACHT
	_seconds = 0.0
	_host_broadcast_state()


func _host_broadcast_state() -> void:
	ctx.net.broadcast(&"golven:state", _state())


func _host_on_joined(peer_id: int) -> void:
	ctx.net.send_to(peer_id, &"golven:state", _state())


func _state() -> Array:
	return [String(_phase), _wave, _seconds, _lives, _lives_max]


func _pay(amount: int, reason: StringName) -> void:
	var treasury := ctx.service(&"treasury")
	if treasury != null and treasury.has_method("add"):
		treasury.add(amount, reason)


# --- every peer ------------------------------------------------------------

func _on_state(_sender: int, payload: Variant) -> void:
	var state: Array = payload
	_phase = StringName(str(state[0]))
	_wave = state[1]
	_seconds = state[2]
	_lives = state[3]
	_lives_max = state[4]
	_show_left()
	_announced = true
	if _phase != _told_phase or _wave != _told_wave:
		_told_phase = _phase
		_told_wave = _wave
		ctx.bus.emit(&"waves.phase", {
			"phase": _phase, "wave": _wave, "of": waves.size(), "seconds": seconds_left(),
		})


func _on_cleared(_sender: int, payload: Variant) -> void:
	ctx.bus.emit(&"waves.cleared", payload as Dictionary)


func _on_lost(_sender: int, payload: Variant) -> void:
	var data: Dictionary = payload
	_lives = int(data.get("left", _lives))
	_lives_max = int(data.get("max", _lives_max))
	_show_left()
	ctx.bus.emit(&"waves.lost", data)


func _on_reset(_sender: int, _payload: Variant) -> void:
	ctx.bus.emit(&"match.reset", {})


func _on_arena_loaded(_data: Dictionary) -> void:
	if ctx.net.is_host() and _phase == WACHT:
		_lives_max = _marker_lives()
		_lives = _lives_max
		if _announced:
			_host_broadcast_state()
	_show_left()


func _unhandled_input(event: InputEvent) -> void:
	if ctx == null or ctx.headless or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if event.is_action_pressed(&"golven_next") and not event.is_echo():
		if _phase == GEWONNEN or _phase == VERLOREN:
			request_restart()
		else:
			request_next()


# --- helpers ---------------------------------------------------------------

## How tough the players asked for it, at the map table of the hub.
func _asked_hardness() -> float:
	var campaign := ctx.service(&"campaign")
	return float(campaign.hardness()) if campaign != null and campaign.has_method("hardness") else 1.0


func _players() -> int:
	var count := 1
	var kolvers := ctx.service(&"kolvers")
	if kolvers != null and kolvers.has_method("kolver_count"):
		count = int(kolvers.kolver_count())
	return clampi(count, 1, max_players_scaled)


func _scaled_count(count: int, players: int) -> int:
	return maxi(roundi(float(count) * (1.0 + count_per_extra_player * float(players - 1))), 1)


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
		marker.show_left(_lives)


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
