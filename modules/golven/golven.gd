extends "res://modules/golven/regie.gd"
## The match director of a defence: waves of spirits come for what the Have
## keeps. Its brother for an attack is bestorming; regie.gd tells what both do.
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
## The rules are in slarp/regie/golven.slarp (class SlarpWaves).

## The waves of the match, in order.
@export var waves: Array[Golf] = []:
	set(value):
		waves = value
		_tell_waves()
## Seconds to build between one wave and the next.
@export_range(1.0, 300.0, 0.5) var eb_seconds := 25.0

@export_group("Rewards")
## Duiten for beating a wave: this, plus `wave_bonus_per_wave` times its number.
@export var wave_bonus_base := 25
@export var wave_bonus_per_wave := 5

var _prune_elapsed := 0.0


func kind() -> StringName:
	return &"verdediging"


func wave_count() -> int:
	return waves.size()


func wave_label(index: int = 0) -> String:
	var number := wave() if index <= 0 else index
	if number < 1 or number > waves.size() or waves[number - 1] == null:
		return ""
	return waves[number - 1].label


func targets() -> Array[Dictionary]:
	return []


func _part() -> StringName:
	return &"SlarpWaves"


func _waves() -> Array[Golf]:
	return waves


func _prize() -> StringName:
	return &"golf"


func _host_step(delta: float, mobs: Object) -> PackedFloat64Array:
	_prune_elapsed += delta
	if _prune_elapsed >= 1.0:
		_prune_elapsed = 0.0
		# In case an event was missed.
		if mobs.has_method("ids"):
			_core.keep(PackedFloat64Array(mobs.ids()))
	return _core.step(delta)


func _host_born(id: int) -> void:
	_core.born(id)
