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


func fresh() -> Dictionary:
	var mine := super.fresh()
	mine.merge({"phase": 0, "calling": 0.0, "count": 0, "next_call": call_every})
	return mine


func host_step(spirit: int, mine: Dictionary, mobs: Object, delta: float) -> void:
	if float(mine["calling"]) > 0.0:
		mobs.pace(spirit, 0.0, 0.2)
		mobs.ward(spirit, call_ward, 0.2)
		mine["calling"] = float(mine["calling"]) - delta
		if float(mine["calling"]) <= 0.0:
			mobs.act(spirit, &"")
			_crew_up(spirit, mobs, int(mine["count"]))
		return
	var share: float = mobs.hp_of(spirit) / maxf(mobs.max_hp_of(spirit), 0.01)
	var phase: int = mine["phase"]
	mobs.pace(spirit, _at(phase_pace, phase), 0.2)
	if mine["doing"] == &"":
		# A great hit may take him past two marks: he goes to the last at once.
		while phase < phase_at.size() and share <= phase_at[phase]:
			phase += 1
		if phase != int(mine["phase"]):
			mine["phase"] = phase
			tell(&"phase", spirit, {"phase": phase + 1, "of": phase_at.size() + 1})
			_call(spirit, mine, mobs, crew_count[mini(phase, crew_count.size()) - 1] if not crew_count.is_empty() else 0)
			return
		if phase > 0 and call_every > 0.0:
			mine["next_call"] = float(mine["next_call"]) - delta
			if float(mine["next_call"]) <= 0.0:
				_call(spirit, mine, mobs, call_count)
				return
	super.host_step(spirit, mine, mobs, delta)


func pause_of(spirit: int, _mobs: Object) -> float:
	return every_seconds * _at(phase_pause, int(mind_of(spirit)["phase"]))


func _at(values: PackedFloat32Array, phase: int) -> float:
	return values[mini(phase, values.size() - 1)] if not values.is_empty() else 1.0


func _call(spirit: int, mine: Dictionary, mobs: Object, count: int) -> void:
	mine["calling"] = maxf(call_seconds, 0.05)
	mine["next_call"] = call_every
	mine["count"] = count
	mobs.act(spirit, &"roep")
	tell(&"calls", spirit, {"count": count})


func _crew_up(spirit: int, mobs: Object, count: int) -> void:
	var alive := 0
	for other: int in mobs.ids():
		alive += 1 if mobs.kind_of(other) == crew else 0
	# As tough as he is, against his own kind.
	var scale: float = mobs.max_hp_of(spirit) / maxf(float(mobs.info(mobs.kind_of(spirit)).get("hp", 1.0)), 1.0)
	var here: float = mobs.progress_of(spirit)
	count = mini(count, crew_most - alive)
	for index in count:
		var along := lerpf(crew_spread, -crew_spread * 0.5, float(index) / maxf(count - 1, 1.0))
		mobs.spawn(crew, mobs.lane_of(spirit), scale, maxf(here + along, 0.0))


func hear(what: StringName, data: Dictionary) -> void:
	super.hear(what, data)
	match what:
		&"phase":
			emit(&"mob.phase", data)
		&"calls":
			streken.wave(data["pos"] + Vector3.DOWN, crew_spread)
			emit(&"mob.called", data)
