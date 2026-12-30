extends "res://modules/golven/regie.gd"
## The match director of an attack: the players go to the enemy instead of
## waiting for them. Its brother for a defence is golven; regie.gd tells what
## both do.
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
## The rules are in slarp/regie/bestorming.slarp (class SlarpSiege).
##
## Uses besides what regie.gd uses: "mobs" (stand, shield, alive_count, hp_of,
## max_hp_of) and "arena" (markers "nestplek" and "slaper").
##
## Service "waves":
##   targets() -> Array[Dictionary]  [{label, id, hp, hp_max, pos, down, heart, open, asleep}],
##                                   `id` of its spirit, or -1
## Bus: emits "nest.broken" {label, pos, left, heart} on every peer, before the
## "waves.cleared" of that nest. Reacts to "mob.hit" (host).
## Net: event "waves:broken" (host to all).

@export_group("Files")
## What a nest sends, lightest first. The lane of a file is that of its nest.
@export var sorties: Array[Golf] = []:
	set(value):
		sorties = value
		_tell_waves()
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
@export var finale: Golf:
	set(value):
		finale = value
		_tell_waves()
## Every minute of the attack makes new spirits this much tougher.
@export_range(0.0, 1.0, 0.01) var tougher_per_minute := 0.06

@export_group("Nests")
## Seconds of quiet after a nest falls.
@export_range(0.0, 120.0, 0.5) var rest_seconds := 20.0
## While the heart is shut it takes this share of any damage.
@export_range(0.0, 1.0, 0.01) var shut_factor := 0.0
## Duiten for a broken nest.
@export var nest_bonus := 90
## Every kolver past the first makes a nest this much tougher.
@export_range(0.0, 2.0, 0.05) var nest_hp_per_extra_player := 0.7

## What each Nestplek says, in the order of the core: the heart last.
var _nests: Array[Dictionary] = []


func _module_setup() -> void:
	super()
	ctx.net.on_event(&"waves:broken", _on_broken)
	ctx.bus.on(&"mob.hit", _host_on_hit)
	_find_nests()


# --- service ---------------------------------------------------------------

func kind() -> StringName:
	return &"bestorming"


func wave_count() -> int:
	return maxi(_nests.size(), 1)


func wave_label(index: int = 0) -> String:
	var at := (wave() if index <= 0 else index) - 1
	return _nests[at]["label"] if at >= 0 and at < _nests.size() else ""


func targets() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var mobs := ctx.service(&"mobs")
	var seen: PackedFloat64Array = _core.nests()
	for index in _nests.size():
		var nest := _nests[index]
		var id := int(seen[index * 4])
		var down := seen[index * 4 + 1] > 0.0
		var hp := 0.0
		var hp_max := 1.0
		if mobs != null and id >= 0 and not down:
			hp = maxf(float(mobs.hp_of(id)), 0.0)
			hp_max = maxf(float(mobs.max_hp_of(id)), 1.0)
		out.append({
			"label": nest["label"], "id": id, "hp": hp, "hp_max": hp_max, "pos": nest["pos"], "down": down,
			"heart": nest["heart"], "open": seen[index * 4 + 2] > 0.0, "asleep": seen[index * 4 + 3] > 0.0,
		})
	return out


# --- input for the core ----------------------------------------------------

func _part() -> StringName:
	return &"SlarpSiege"


## The finale is the last one for the core, also when there is none.
func _waves() -> Array[Golf]:
	var all := sorties.duplicate()
	all.append(finale)
	return all


func _find_nests() -> void:
	_nests.clear()
	var hearts: Array[Dictionary] = []
	for marker in ctx.markers(&"nestplek"):
		var nest := {"pos": (marker as Node3D).global_position}
		for key: String in ["label", "kind", "lane", "distance", "hp_scale", "heart"]:
			nest[key] = marker.get(key)
		(hearts if nest["heart"] else _nests).append(nest)
	_nests.append_array(hearts)
	var rows := PackedFloat64Array()
	for nest in _nests:
		rows.append_array(Kern.row(nest, _core.place_names()))
	_core.set_nests(rows)


# --- host: the attack ------------------------------------------------------

func _prize() -> StringName:
	return &"nest"


func _host_step(delta: float, mobs: Object) -> PackedFloat64Array:
	return _core.step(delta, int(mobs.alive_count()))


func _host_do(what: Event, a: float, b: float, c: float) -> void:
	var mobs := ctx.service(&"mobs")
	match what:
		Event.STAND:
			_host_stand(mobs, int(a), b)
		Event.SLEEPERS:
			for sleeper in ctx.markers(&"slaper"):
				for spot: Vector2 in sleeper.spots():
					mobs.stand(str(sleeper.get("kind")), int(sleeper.get("lane")), spot.y, spot.x, float(sleeper.get("hp_scale")))
		Event.SHIELD:
			if mobs.has_method("shield"):
				mobs.shield(int(a), b, c)
		Event.BROKEN:
			var nest := _nests[int(a)]
			ctx.net.broadcast(&"waves:broken",
					{"label": nest["label"], "pos": nest["pos"], "left": int(b), "heart": nest["heart"]})


func _host_stand(mobs: Object, index: int, hp: float) -> void:
	var nest := _nests[index]
	var id := int(mobs.stand(str(nest["kind"]), int(nest["lane"]), float(nest["distance"]), 0.0, hp))
	_core.stood(index, id)
	if id < 0:
		push_warning("[bestorming] no nest '%s' could stand on road %d" % [nest["label"], nest["lane"]])


func _host_on_hit(data: Dictionary) -> void:
	if ctx.net.is_host():
		_host_act(_core.hit(int(data.get("id", -1))))


# --- every peer ------------------------------------------------------------

func _on_broken(_sender: int, payload: Variant) -> void:
	ctx.bus.emit(&"nest.broken", payload as Dictionary)


func _on_arena_loaded(data: Dictionary) -> void:
	_find_nests()
	super(data)
