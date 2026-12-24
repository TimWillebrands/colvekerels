extends RefCounted
## Plays a Schijnwedstrijd: sends the bus events a real match sends, so that
## whatever listens to a match follows this one. The order of the events is
## that of modules/golven and modules/geesten: a leak and then its cheese, a
## wave cleared and then the next phase.
##
## advance() moves it on; whoever owns it calls that and decides how fast.

const Bus = preload("res://core/bus.gd")

const WACHT := &"wacht"
const EB := &"eb"
const VLOED := &"vloed"
const GEWONNEN := &"gewonnen"
const VERLOREN := &"verloren"
const KIND := &"kaasdief"

## The match has reached its end; stop() does not send this.
signal ended(won: bool)

## How fast whoever owns it plays it: the seconds an ebb is said to last are
## the seconds it will take at this speed.
var speed := 1.0

var _bus: Bus
var _match: Schijnwedstrijd   # null while nothing is played
var _at := 0.0                # 0..1, how far the match is
var _phases: Array = []       # [moment, phase, wave], the ones still to come
var _wave := 1
var _out: Array[int] = []     # the ids of the spirits out
var _last_id := 0
var _leaked := 0
var _leaked_before := 0       # when this wave began


func _init(bus: Bus) -> void:
	_bus = bus


func is_running() -> bool:
	return _match != null


func running() -> Schijnwedstrijd:
	return _match


## How far the match is, 0..1; it stays where it was after the end.
func place() -> float:
	return _at


## Starts a match from its beginning, with everything of the one before gone.
func start(wedstrijd: Schijnwedstrijd) -> void:
	_match = null
	_at = 0.0
	_out.clear()
	_leaked = 0
	_leaked_before = 0
	_wave = 1
	_phases.clear()
	var slot := (1.0 - wedstrijd.start_share) / wedstrijd.waves
	for index in wedstrijd.waves:
		var begin := wedstrijd.start_share + slot * index
		_phases.append([begin, EB, index + 1])
		_phases.append([begin + slot * wedstrijd.ebb_share, VLOED, index + 1])
	_bus.emit(&"match.reset", {})
	_match = wedstrijd
	_send_phase(WACHT, 1)


## Leaves the match where it is. Whoever wants the traces of it gone sends
## "match.reset".
func stop() -> void:
	_match = null


func advance(seconds: float) -> void:
	if _match == null:
		return
	var until := minf(_at + seconds / maxf(_match.seconds, 0.1), 1.0)
	# Everything up to a change of phase first, so a long step still sends
	# the events of each wave inside that wave.
	while not _phases.is_empty() and float(_phases[0][0]) <= until:
		var next: Array = _phases.pop_front()
		_at = next[0]
		_follow(_at)
		if next[1] == EB and int(next[2]) > 1:
			_send_cleared()
		_wave = next[2]
		_send_phase(next[1], _wave)
	_at = until
	_follow(_at)
	if _at >= 1.0:
		_end()


func _end() -> void:
	var won := _match.won
	if won:
		_send_cleared()
	_send_phase(GEWONNEN if won else VERLOREN, _wave)
	while not _out.is_empty():
		_send_died()
	_match = null
	ended.emit(won)


## Sends what it takes to have as many spirits out, and thieves through, as
## the match says at that moment.
func _follow(moment: float) -> void:
	var through := _match.leaks_at(moment)
	while _leaked < through:
		if _out.is_empty():
			_send_spawned()
		_send_leaked()
	var out := _match.spirits_at(moment)
	while _out.size() < out:
		_send_spawned()
	while _out.size() > out:
		_send_died()


func _send_phase(phase: StringName, wave: int) -> void:
	var seconds := 0.0
	if phase == EB:
		seconds = _match.seconds * (1.0 - _match.start_share) / _match.waves * _match.ebb_share / maxf(speed, 0.01)
	_bus.emit(&"waves.phase", {"phase": phase, "wave": wave, "of": _match.waves, "seconds": seconds})


func _send_cleared() -> void:
	_bus.emit(&"waves.cleared", {"wave": _wave, "of": _match.waves, "flawless": _leaked == _leaked_before})
	_leaked_before = _leaked


func _send_spawned() -> void:
	_last_id += 1
	_out.append(_last_id)
	_bus.emit(&"mob.spawned", {"id": _last_id, "kind": KIND, "pos": Vector3.ZERO})


func _send_died() -> void:
	_bus.emit(&"mob.died", {"id": _out.pop_front(), "kind": KIND, "pos": Vector3.ZERO,
			"by": 0, "source": &"", "reward": 0})


func _send_leaked() -> void:
	var before := maxi(_match.cheeses - _leaked * _match.steals, 0)
	_leaked += 1
	var left := maxi(_match.cheeses - _leaked * _match.steals, 0)
	_bus.emit(&"mob.leaked", {"id": _out.pop_front(), "kind": KIND, "pos": Vector3.ZERO, "steals": _match.steals})
	if left < before:
		_bus.emit(&"waves.cheese", {"left": left, "max": _match.cheeses, "lost": before - left, "pos": Vector3.ZERO})
