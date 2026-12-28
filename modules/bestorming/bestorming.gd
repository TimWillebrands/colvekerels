extends "res://core/module.gd"
## The match director of an attack: the players go to the enemy instead of
## waiting for them. Its brother for a defence is golven; a ruleset has one of
## the two, and both are the service "waves", so everything that follows a
## match (the screen, the music, classes, the campaign) follows either.
##
## Not every nest has to be awake at once (`awake_at_start`): one that sleeps
## sends nothing until a nest before it falls, or until someone strikes it.
## Every Slaper of the level is a few spirits that stand asleep on a road.
##
## Every Nestplek of the level is a nest: a spirit that stands still at the
## head of its road. A living nest sends files of spirits down that road, on
## its own clock, harder as the attack goes on. Break it and the road falls
## silent for a while. When all are broken the heart opens, with everything
## that is left (`finale`). Break the heart: gewonnen. What reaches the Have
## takes lives like in a defence; none left: verloren.
##
## A match goes: wacht (the nests stand; build, then begin, or strike a nest)
## -> vloed (under attack) -> eb (a nest just fell: `rest_seconds` of quiet)
## -> vloed -> ... -> gewonnen. A "wave" here is a nest: wave() counts the
## broken ones plus one, the heart is the last.
##
## Uses services "mobs" (stand, spawn, ids, hp_of, max_hp_of, position_of,
## kinds, clear, ward), "arena" (markers "nestplek", "slaper" and "have"), "kolvers"
## (kolver_count), "treasury" (add) and "campaign" (hardness).
##
## Service "waves": as golven (phase, wave, wave_count, wave_label,
## seconds_left, preview, lives, lives_max, lives_words, request_next,
## request_restart), and
##   kind() -> &"bestorming"
##   targets() -> Array[Dictionary]  [{label, hp, hp_max, pos, down, heart, open, asleep}]
## Bus: emits "waves.phase", "waves.cleared" (a nest fell), "waves.lost" and
## "match.reset" as golven does, and "nest.broken" {label, pos, left, heart},
## on every peer. Reacts to "mob.hit", "mob.died", "mob.leaked" (host) and
## "arena.loaded".
## Net: events "bestorming:ask" (to host), "bestorming:state",
## "bestorming:broken", "bestorming:lost", "bestorming:reset" (host to all).
## Input: G (golven_next) begins, or ends a rest early; after the match it
## starts over.
## Command line: --golven-auto begins at once (for tests).

const InputUtil = preload("res://core/input_util.gd")

const WACHT := &"wacht"
const EB := &"eb"
const VLOED := &"vloed"
const GEWONNEN := &"gewonnen"
const VERLOREN := &"verloren"

@export_group("Files")
## What a nest sends, lightest first. The lane of a file is that of its nest.
@export var sorties: Array[Golf] = []
## Seconds between two files of one nest.
@export_range(3.0, 120.0, 0.5) var sortie_seconds := 26.0
## Seconds between the first files of one nest and the next.
@export_range(0.0, 60.0, 0.5) var stagger_seconds := 9.0
## Every nest that is broken makes the others send files so many steps heavier.
@export_range(0, 10) var steps_per_nest := 2
## How many nests, in the order they have in the level, send files from the
## beginning. 0: all of them.
@export_range(0, 12) var awake_at_start := 0
## And how many more wake each time one falls.
@export_range(0, 12) var awake_per_nest := 1
## No new file while more spirits than this are on the roads.
@export_range(5, 300) var most_alive := 70
## What comes when the heart opens, on the lanes its files name.
@export var finale: Golf
## Every minute of the attack makes new spirits this much tougher.
@export_range(0.0, 1.0, 0.01) var tougher_per_minute := 0.06

@export_group("Match")
## Seconds of quiet after a nest falls.
@export_range(0.0, 120.0, 0.5) var rest_seconds := 20.0
## Lives when the level has no Have marker.
@export_range(1, 200) var lives_fallback := 20
## How tough every spirit and nest is.
@export_range(0.1, 10.0, 0.05) var difficulty := 1.0
## While the heart is shut it takes this share of any damage.
@export_range(0.0, 1.0, 0.01) var shut_factor := 0.0

@export_group("Rewards")
## Duiten for a broken nest.
@export var nest_bonus := 90
## Duiten for every second of rest left when someone ends it early.
@export_range(0.0, 20.0, 0.1) var early_bonus_per_second := 1.0

@export_group("More players")
@export_range(0.0, 2.0, 0.05) var count_per_extra_player := 0.45
@export_range(0.0, 2.0, 0.05) var hp_per_extra_player := 0.15
## Every kolver past the first makes a nest this much tougher.
@export_range(0.0, 2.0, 0.05) var nest_hp_per_extra_player := 0.7
@export_range(1, 12) var max_players_scaled := 6

## One nest, as every peer knows it.
class Nest:
	var label := ""
	var pos := Vector3.ZERO
	var lane := 0
	var heart := false
	var down := false
	var struck := false
	var mob := -1
	# host
	var marker: Node
	var clock := 0.0
	var sent := 0


var _phase: StringName = WACHT
var _seconds := 0.0
var _lives := 20
var _lives_max := 20
var _nests: Array[Nest] = []
var _told_phase: StringName = &""
var _told_wave := 0

# host
var _started := false
var _time := 0.0
var _clock := 0.0
var _schedule: Array[Dictionary] = []  # {at, kind, lane, hp}
var _flawless := true
var _heart_open := false
var _guarded := false  # host: the heart is shut and nothing hurts it
var _placed := false


func _module_setup() -> void:
	InputUtil.ensure_key(&"golven_next", KEY_G)
	InputUtil.ensure_pad(&"golven_next", JOY_BUTTON_Y)
	ctx.net.on_event(&"bestorming:ask", _host_on_ask)
	ctx.net.on_event(&"bestorming:state", _on_state)
	ctx.net.on_event(&"bestorming:broken", _on_broken)
	ctx.net.on_event(&"bestorming:lost", _on_lost)
	ctx.net.on_event(&"bestorming:reset", _on_reset)
	ctx.bus.on(&"mob.hit", _host_on_hit)
	ctx.bus.on(&"mob.died", _host_on_died)
	ctx.bus.on(&"mob.leaked", _host_on_leaked)
	ctx.bus.on(&"arena.loaded", func(_data: Dictionary) -> void: _find_nests())
	ctx.provide(&"waves", self)
	_find_nests()
	_lives_max = _marker_lives()
	_lives = _lives_max


func _module_start() -> void:
	if not ctx.net.is_host():
		return
	ctx.net.peer_joined.connect(_host_on_joined)
	_started = true
	if ctx.args.has("golven-auto"):
		await get_tree().physics_frame
		await get_tree().physics_frame
		request_next()


func _module_teardown() -> void:
	if ctx.net.peer_joined.is_connected(_host_on_joined):
		ctx.net.peer_joined.disconnect(_host_on_joined)


# --- service ---------------------------------------------------------------

func phase() -> StringName:
	return _phase


func wave() -> int:
	return mini(_down_count() + 1, wave_count())


func wave_count() -> int:
	return maxi(_nests.size(), 1)


func wave_label(index: int = 0) -> String:
	var at := (wave() if index <= 0 else index) - 1
	return _nests[at].label if at >= 0 and at < _nests.size() else ""


func seconds_left() -> float:
	return maxf(_seconds, 0.0) if _phase == EB else 0.0


func preview() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var heart_next := _down_count() >= _nests.size() - 1
	var golf := finale if heart_next and finale != null else _sortie(_down_count() * steps_per_nest)
	if golf == null:
		return out
	for entry in golf.totals():
		out.append({"kind": entry["kind"], "count": _scaled_count(int(entry["count"]), _players())})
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
	return &"bestorming"


func targets() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var mobs := ctx.service(&"mobs")
	for nest in _nests:
		var hp := 0.0
		var hp_max := 1.0
		if mobs != null and nest.mob >= 0 and not nest.down:
			hp = maxf(float(mobs.hp_of(nest.mob)), 0.0)
			hp_max = maxf(float(mobs.max_hp_of(nest.mob)), 1.0)
		out.append({
			"label": nest.label, "hp": hp, "hp_max": hp_max, "pos": nest.pos,
			"down": nest.down, "heart": nest.heart, "open": not nest.heart or _heart_is_open(),
			"asleep": not nest.heart and not _awake(nest),
		})
	return out


func request_next() -> void:
	ctx.net.send_to_host(&"bestorming:ask", "next")


func request_restart() -> void:
	ctx.net.send_to_host(&"bestorming:ask", "restart")


func debug_text() -> String:
	return "bestorming: %s, %d/%d nests down, lives %d/%d, %d to come" % [
		_phase, _down_count(), _nests.size(), _lives, _lives_max, _schedule.size()]


# --- host: the attack --------------------------------------------------------

func _find_nests() -> void:
	_nests.clear()
	var arena := ctx.service(&"arena")
	var hearts: Array[Nest] = []
	if arena != null and arena.has_method("markers"):
		for marker: Node in arena.markers(&"nestplek"):
			var nest := Nest.new()
			nest.marker = marker
			nest.label = str(marker.get("label"))
			nest.lane = int(marker.get("lane"))
			nest.heart = bool(marker.get("heart"))
			nest.pos = (marker as Node3D).global_position
			if nest.heart:
				hearts.append(nest)
			else:
				_nests.append(nest)
	_nests.append_array(hearts)
	_placed = false


## Puts the nests down. They stand from the first minute, so players can go
## and look; the first hit on one begins the attack.
func _host_place() -> void:
	var mobs := ctx.service(&"mobs")
	if mobs == null or not mobs.has_method("stand") or _nests.is_empty():
		return
	_placed = true
	var hp := difficulty * _asked_hardness() * (1.0 + nest_hp_per_extra_player * float(_players() - 1))
	for nest in _nests:
		if nest.down:
			continue
		nest.mob = int(mobs.stand(
			str(nest.marker.get("kind")), nest.lane, float(nest.marker.get("distance")), 0.0,
			hp * float(nest.marker.get("hp_scale"))))
		if nest.mob < 0:
			push_warning("[bestorming] no nest '%s' could stand on road %d" % [nest.label, nest.lane])
	_host_lay_sleepers(mobs)
	_host_broadcast_state()


func _host_lay_sleepers(mobs: Object) -> void:
	var arena := ctx.service(&"arena")
	if _phase != WACHT or arena == null or not arena.has_method("markers"):
		return
	for sleeper: Node in arena.markers(&"slaper"):
		for spot: Vector2 in sleeper.spots():
			mobs.stand(str(sleeper.get("kind")), int(sleeper.get("lane")), spot.y, spot.x, float(sleeper.get("hp_scale")))


## Does this nest send files now?
func _awake(nest: Nest) -> bool:
	if nest.heart:
		return _heart_open
	if awake_at_start == 0 or nest.struck:
		return true
	return _nests.find(nest) < awake_at_start + _down_count() * awake_per_nest


func _host_on_ask(_sender: int, data: Variant) -> void:
	var what := str(data)
	if what == "next":
		if _phase == WACHT:
			_host_begin()
		elif _phase == EB:
			var bonus := roundi(maxf(_seconds, 0.0) * early_bonus_per_second)
			_host_on_with_it()
			if bonus > 0:
				_pay(bonus, &"vroeg")
	elif what == "restart" and (_phase == GEWONNEN or _phase == VERLOREN):
		_host_restart()


func _host_begin() -> void:
	_time = 0.0
	_clock = 0.0
	_schedule.clear()
	var turn := 0
	for nest in _nests:
		if not nest.heart:
			nest.clock = stagger_seconds * turn
			nest.sent = 0
			turn += 1
	_flawless = true
	_phase = VLOED
	_seconds = 0.0
	_host_check_heart()
	_host_broadcast_state()


## The rest is over: the living nests go on.
func _host_on_with_it() -> void:
	_phase = VLOED
	_seconds = 0.0
	_flawless = true
	_host_check_heart()
	_host_broadcast_state()


func _physics_process(delta: float) -> void:
	if ctx == null:
		return
	if _phase == EB:
		_seconds -= delta
	if not ctx.net.is_host() or not _started:
		return
	if not _placed:
		_host_place()
	_host_guard_heart()
	if _phase == EB and _seconds <= 0.0:
		_host_on_with_it()
	if _phase != VLOED and _phase != EB:
		return
	_time += delta
	_clock += delta
	_host_spawn_due()
	if _phase == VLOED:
		for nest in _nests:
			if not nest.down and _awake(nest):
				nest.clock -= delta
				if nest.clock <= 0.0:
					nest.clock = sortie_seconds
					_host_sortie(nest)


func _host_sortie(nest: Nest) -> void:
	var mobs := ctx.service(&"mobs")
	if mobs == null or int(mobs.alive_count()) + _schedule.size() > most_alive:
		nest.clock = sortie_seconds * 0.35  # the road is full: soon again
		return
	_host_plan(_sortie(nest.sent + _down_count() * steps_per_nest), nest.lane)
	nest.sent += 1


## Puts the files of a wave in the schedule. `lane` -1: the lanes they name.
func _host_plan(golf: Golf, lane: int) -> void:
	if golf == null:
		return
	var players := _players()
	var mobs := ctx.service(&"mobs")
	var known: Array = mobs.kinds() if mobs != null and mobs.has_method("kinds") else []
	var hp := difficulty * _asked_hardness() * golf.hp_scale * (1.0 + hp_per_extra_player * float(players - 1)) \
			* (1.0 + tougher_per_minute * _time / 60.0)
	for group in golf.groups:
		if group == null or (not known.is_empty() and not known.has(group.kind)):
			continue
		for index in _scaled_count(group.count, players):
			_schedule.append({
				"at": _clock + group.delay + group.interval * index,
				"kind": group.kind, "lane": lane if lane >= 0 else group.lane, "hp": hp,
			})
	_schedule.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["at"] < b["at"])


func _host_spawn_due() -> void:
	var mobs := ctx.service(&"mobs")
	while mobs != null and not _schedule.is_empty() and float(_schedule[0]["at"]) <= _clock:
		var next: Dictionary = _schedule.pop_front()
		mobs.spawn(next["kind"], next["lane"], next["hp"])


## Opens the heart once nothing else stands.
func _host_check_heart() -> void:
	if _heart_open or not _heart_is_open():
		return
	_heart_open = true
	for nest in _nests:
		if nest.heart:
			nest.clock = sortie_seconds
	_host_plan(finale, -1)


func _heart_is_open() -> bool:
	for nest in _nests:
		if not nest.heart and not nest.down:
			return false
	return true


## While it is shut nothing hurts the heart.
func _host_guard_heart() -> void:
	var mobs := ctx.service(&"mobs")
	if mobs == null or not mobs.has_method("shield"):
		return
	if _heart_is_open():
		if _guarded:
			_guarded = false
			for nest in _nests:
				if nest.heart and nest.mob >= 0:
					mobs.shield(nest.mob, 1.0, 0.0)
		return
	_guarded = true
	for nest in _nests:
		if nest.heart and nest.mob >= 0 and not nest.down:
			mobs.shield(nest.mob, shut_factor, 0.5)


func _host_on_hit(data: Dictionary) -> void:
	if not ctx.net.is_host():
		return
	var nest := _nest_of(int(data.get("id", -1)))
	if nest == null:
		return
	var woken := not nest.struck and not _awake(nest)
	nest.struck = true
	if _phase == WACHT:
		_host_begin()
	elif woken:
		_host_broadcast_state()


func _host_on_died(data: Dictionary) -> void:
	if not ctx.net.is_host():
		return
	var nest := _nest_of(int(data.get("id", -1)))
	if nest == null or nest.down or _phase == VERLOREN:
		return
	if _phase == WACHT:
		_host_begin()
	nest.down = true
	var number := _down_count()
	ctx.net.broadcast(&"bestorming:broken", {
		"label": nest.label, "pos": nest.pos, "left": _nests.size() - number, "heart": nest.heart,
		"wave": number, "of": wave_count(), "flawless": _flawless,
	})
	_pay(nest_bonus, &"nest")
	# Its files that were still to come do not come any more.
	_schedule = _schedule.filter(func(item: Dictionary) -> bool: return int(item["lane"]) != nest.lane)
	if number >= _nests.size():
		_host_end(GEWONNEN)
		return
	_phase = EB
	_seconds = rest_seconds
	_host_broadcast_state()


func _host_on_leaked(data: Dictionary) -> void:
	if not ctx.net.is_host() or (_phase != VLOED and _phase != EB):
		return
	var steals := maxi(int(data.get("steals", 1)), 0)
	if steals == 0:
		return
	_flawless = false
	var left := maxi(_lives - steals, 0)
	ctx.net.broadcast(&"bestorming:lost", {
		"left": left, "max": _lives_max, "lost": _lives - left, "pos": _item_position(left),
	})
	if left == 0:
		_host_end(VERLOREN)


func _host_end(how: StringName) -> void:
	_schedule.clear()
	_phase = how
	_seconds = 0.0
	var mobs := ctx.service(&"mobs")
	if mobs != null and mobs.has_method("clear"):
		mobs.clear()
	_host_broadcast_state()


func _host_restart() -> void:
	_schedule.clear()
	_heart_open = false
	_time = 0.0
	ctx.net.broadcast(&"bestorming:reset", {})
	_lives_max = _marker_lives()
	_lives = _lives_max
	_phase = WACHT
	_seconds = 0.0
	for nest in _nests:
		nest.down = false
		nest.struck = false
		nest.mob = -1
	_placed = false
	_host_broadcast_state()


func _host_broadcast_state() -> void:
	ctx.net.broadcast(&"bestorming:state", _state())


func _host_on_joined(peer_id: int) -> void:
	ctx.net.send_to(peer_id, &"bestorming:state", _state())


func _state() -> Array:
	var nests := []
	for nest in _nests:
		nests.append([nest.mob, nest.down, nest.struck])
	return [String(_phase), _seconds, _lives, _lives_max, nests]


# --- every peer ----------------------------------------------------------------

func _on_state(_sender: int, payload: Variant) -> void:
	var state: Array = payload
	_phase = StringName(str(state[0]))
	_seconds = state[1]
	_lives = state[2]
	_lives_max = state[3]
	var told: Array = state[4]
	for index in mini(told.size(), _nests.size()):
		_nests[index].mob = int(told[index][0])
		_nests[index].down = bool(told[index][1])
		_nests[index].struck = bool(told[index][2])
	_show_left()
	if _phase != _told_phase or wave() != _told_wave:
		_told_phase = _phase
		_told_wave = wave()
		ctx.bus.emit(&"waves.phase", {"phase": _phase, "wave": wave(), "of": wave_count(), "seconds": seconds_left()})


func _on_broken(_sender: int, payload: Variant) -> void:
	var told: Dictionary = payload
	ctx.bus.emit(&"nest.broken", {
		"label": told["label"], "pos": told["pos"], "left": told["left"], "heart": told["heart"]})
	ctx.bus.emit(&"waves.cleared", {"wave": told["wave"], "of": told["of"], "flawless": told["flawless"]})


func _on_lost(_sender: int, payload: Variant) -> void:
	var data: Dictionary = payload
	_lives = int(data.get("left", _lives))
	_lives_max = int(data.get("max", _lives_max))
	_show_left()
	ctx.bus.emit(&"waves.lost", data)


func _on_reset(_sender: int, _payload: Variant) -> void:
	ctx.bus.emit(&"match.reset", {})


func _unhandled_input(event: InputEvent) -> void:
	if ctx == null or ctx.headless or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if event.is_action_pressed(&"golven_next") and not event.is_echo():
		if _phase == GEWONNEN or _phase == VERLOREN:
			request_restart()
		else:
			request_next()


# --- helpers -------------------------------------------------------------------

func _sortie(step: int) -> Golf:
	return sorties[clampi(step, 0, sorties.size() - 1)] if not sorties.is_empty() else null


func _down_count() -> int:
	var count := 0
	for nest in _nests:
		if nest.down:
			count += 1
	return count


func _nest_of(mob: int) -> Nest:
	for nest in _nests:
		if nest.mob == mob and mob >= 0:
			return nest
	return null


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
	return maxi(int(marker.get("lives")), 1) if marker != null and "lives" in marker else lives_fallback


func _show_left() -> void:
	var marker := _marker()
	if marker != null and marker.has_method("show_left"):
		marker.show_left(_lives)


func _item_position(index: int) -> Variant:
	var marker := _marker()
	if marker != null and marker.has_method("item_position"):
		return marker.item_position(index)
	return (marker as Node3D).global_position if marker is Node3D else null


func _pay(amount: int, reason: StringName) -> void:
	var treasury := ctx.service(&"treasury")
	if treasury != null and treasury.has_method("add"):
		treasury.add(amount, reason)
