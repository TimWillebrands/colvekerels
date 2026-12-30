extends "res://modules/muziek/orkest.gd"
## An orchestra nobody hears: a clock and no engine. A host without sound
## (headless, --muziek=uit, no addon) conducts on it for its guests. It runs
## on the time of the game and costs next to nothing. Speech keeps time on it
## too, so a text on a screen types along where nothing sounds.

var _tempo := 105.0
var _running := false
var _into := 0.0   # ticks gone by that were not counted yet
var _talk_into := 0.0   # the same in seconds, for the clock of speech


func open(_bus_name: StringName, _db: float, _seconds: float, _nobody := true) -> bool:
	return true


func is_open() -> bool:
	return true


func set_tempo(bpm: float) -> void:
	_tempo = maxf(bpm, 1.0)


func start() -> void:
	_tick = 0
	_into = 1.0   # the first tick falls at once
	_running = true


func stop() -> void:
	_running = false


func talk() -> void:
	super()
	_talk_into = TALK_STEP   # so does this one


func _process(delta: float) -> void:
	_talk_into += delta
	while _talking and _talk_into >= TALK_STEP:
		_talk_into -= TALK_STEP
		_on_talk_step()
	_into += delta * _tempo / 60.0 * TICKS
	while _running and _into >= 1.0:
		_into -= 1.0
		_on_beat()
