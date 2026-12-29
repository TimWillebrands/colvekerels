extends "res://modules/streken/stamp.gd"
## The Schipper: a boss in phases. He swings his anchor on its chain around him
## at the height of a shin (the stamp's numbers: jump it). When his health falls
## past a mark of `phase_at` he stands still, calls his crew out of the mist
## around him, and goes on faster, swinging sooner. While he calls, towers
## hardly hurt him: that is the moment for a ball. In a later phase he calls
## again every `call_every` seconds.

## Shares of his full health at which the next phase begins, high to low.
@export var phase_at: PackedFloat32Array = [0.66, 0.33]
## Who comes when he calls.
@export var crew := "drenkeling"
## How many come at each phase; the last number counts on.
@export var crew_count: PackedInt32Array = [5, 7]
## Seconds between two calls once the first phase is over. 0: only at a phase.
@export var call_every := 24.0
## How many of them he calls then.
@export var call_count := 3
## He does not call past this many of his crew alive.
@export_range(0, 60) var crew_most := 14
## Seconds he stands and calls; they come at the end of it.
@export var call_seconds := 2.2
## Share of a tower's damage that comes through while he calls.
@export_range(0.0, 1.0, 0.05) var call_ward := 0.25
## His pace and the time between two swings, each phase, against the first.
@export var phase_pace: PackedFloat32Array = [1.0, 1.2, 1.45]
@export var phase_pause: PackedFloat32Array = [1.0, 0.75, 0.55]
## His crew comes up this far before and behind him on his road, in metres.
@export var crew_spread := 6.0


func rule() -> String:
	return "Schipper"


func number(key: String) -> float:
	return streken.kind_number(crew) if key == "crew" else super(key)


func tell_numbers(core: RefCounted, index: int) -> void:
	super(core, index)
	core.set_phases(index, _row(phase_at), _row(crew_count), _row(phase_pace), _row(phase_pause))


func _row(values: Variant) -> PackedFloat64Array:
	return PackedFloat64Array(Array(values))


func told(what: StringName, place: Vector3, a: float, b: float) -> Dictionary:
	match what:
		&"phase":
			return {"phase": int(a), "of": int(b)}
		&"calls":
			return {"count": int(a)}
	return super(what, place, a, b)


func hear(what: StringName, data: Dictionary) -> void:
	super.hear(what, data)
	match what:
		&"phase":
			emit(&"mob.phase", data)
		&"calls":
			streken.wave(data["pos"] + Vector3.DOWN, crew_spread)
			emit(&"mob.called", data)
