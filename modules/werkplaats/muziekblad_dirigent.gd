extends "res://modules/muziek/dirigent.gd"
## The conductor of the game (modules/muziek/dirigent.gd) for the music sheet. What a bar is
## and how it sounds is all his. This lets him do three things that no match asks for: begin
## at a phrase, go round in some bars, and go on in a track that was changed.

const Stuk_ = preload("res://modules/werkplaats/muziekblad_stuk.gd")

## Goes round in these bars of a phrase: [act, Rol, name of the phrase, first bar, last bar].
## Empty: on, as a match goes on.
var loop: Array = []
var _go: Array = []        # the place to begin at, at the next bar line: [act, Rol, name, bar]
var _other: Array = []     # the track to go on in from there: [Stuk, Speelplan, session]


## Begins at a bar of a phrase: [act, Rol, Zin]. "" or why it cannot.
func begin(stuk: Stuk, orkest: Orkest, verse: Array, bar: int) -> String:
	_go = []
	_other = []
	var made := _session(stuk)
	if made[2] == null:
		return made[1].error
	start(stuk, orkest)
	if not is_playing():
		return "this track has nothing to play"
	_plan = made[1]
	_player = made[2]
	_go = [verse[0], verse[1], verse[2].id, bar]
	return ""


## The same track, changed. It is heard from the next bar. "" or why it cannot be played.
func change(stuk: Stuk) -> String:
	var made := _session(stuk)
	if made[2] == null:
		return made[1].error
	_other = made
	return ""


## [the track, its tables, a session that can begin anywhere, or null].
func _session(stuk: Stuk) -> Array:
	var plan := Speelplan.new(stuk)
	var player := Kern.make(&"SlarpWorkshopMusic") if plan.error == "" else null
	if player != null:
		for method: String in ["act", "layer", "phrase"]:
			for row: Array in plan.get(method + "s"):
				if not player.callv(method, row):
					plan.error = "a number of %s is out of its range" % ("a part" if method == "layer" else "a phrase" if method == "phrase" else "an act")
		for row in plan.bindings:
			player.bind(row[0], row[1])
		if plan.error == "" and not player.play(progress, stuk.seed, maxi(1, leave_every), linger):
			plan.error = "every act needs a phrase of its own to play"
	return [stuk, plan, player if plan.error == "" else null]


func _begin_bar(tick: int, led_by: Dictionary = {}) -> void:
	if not _other.is_empty():
		_go_over()
	if not loop.is_empty():
		var here: bool = _zin != null and _act == loop[0] and _role == loop[1] and _zin.id == loop[2]
		if _go.is_empty() and not (here and _bar + 1 >= loop[3] and _bar + 1 <= loop[4]):
			_go = [loop[0], loop[1], loop[2], loop[3]]
	var were := [progress, rest]
	if not loop.is_empty() and _role_stays(loop[1]):
		# In these bars a match cannot have other numbers: it would be somewhere else.
		var share := 1.0 / _stuk.acts.size()
		progress = clampf(progress, loop[0] * share + 0.0001, (loop[0] + 1) * share - 0.0001)
		rest = maxf(rest, 0.5) if loop[1] in [Rol.RUST, Rol.CADENS] else minf(rest, 0.49)
	if not _go.is_empty():
		var id := _plan.find_phrase(_go[0], _go[1], _go[2])
		if id >= 0:
			_skip_to(id, mini(_go[3], _plan.zinnen[id].bars - 1))
			_bars += mini(_go[3], _plan.zinnen[id].bars - 1)
		_go = []
	super(tick, led_by)
	progress = were[0]
	rest = were[1]


static func _role_stays(role: int) -> bool:
	return role != Rol.SLOT


## So that the next bar is `bar` of this phrase, with every part as it would be by then.
func _skip_to(id: int, bar: int) -> void:
	_player.settings(maxi(1, leave_every), linger, flood_bend, minf(_stuk.human * human, 4.0), _stuk.breath)
	_player.jump(id)
	for i in bar:
		_player.bar(progress, pressure, rest, -1.0, -1.0)


## On in the changed track: the same bar of the same round, and what sounds goes on sounding.
func _go_over() -> void:
	var was_plan := _plan
	var was_player := _player
	var was := _stuk
	for control in _held.keys():
		_steer(control, false)
	_stuk = _other[0]
	_plan = _other[1]
	_player = _other[2]
	_other = []
	_pages.clear()
	_patterns.clear()
	for id in _plan.zinnen.size():
		var old := was_plan.find_phrase(_plan.owners[id], _plan.roles[id], _plan.zinnen[id].id)
		if old >= 0:
			_player.set_rounds(id, was_player.rounds(old))
	if was.instruments != _stuk.instruments:
		_events.clear()
		_ringing.clear()
		_orkest.set_instruments(_stuk.instruments)
		_voice_ids.assign(_stuk.instruments.map(func(klank: Klank) -> StringName: return klank.id))
	if was.engine != _stuk.engine:
		for parameter: StringName in Orkest.ENGINE_REST:
			_set_engine(parameter, float(_stuk.engine.get(parameter, Orkest.ENGINE_REST[parameter])))
		if _stuk.engine.has(&"delay_beats"):
			_set_engine(&"delay_beats", float(_stuk.engine[&"delay_beats"]))
	if was.parts.size() != _stuk.parts.size():
		_close_singers()
	_here.resize(_stuk.parts.size())
	_part_on.resize(_stuk.parts.size())
	_part_level.resize(_stuk.parts.size())
	var bars := _bars
	var id := _plan.find_phrase(_act, _role, _zin.id) if _zin != null and _act < _stuk.acts.size() else -1
	_act = mini(_act, _stuk.acts.size() - 1)
	if id >= 0:
		_player.set_rounds(id, _player.rounds(id) - 1)
		_skip_to(id, mini(_bar + 1, _plan.zinnen[id].bars))
		_zin = _plan.zinnen[id]
	else:
		_zin = null
	_player.count(bars)
