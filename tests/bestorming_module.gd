extends "res://core/module.gd"
## Checks the director of an attack: nests stand, the first hit begins it, a
## broken nest gives rest, the heart opens last, breaking it wins, and what
## reaches the Have loses it. Then starting over.
##
##   godot --headless --path . -- --solo --ruleset=res://tests/oefenkaal.tscn \
##       --level=res://tests/bestorming_baan.tscn --with=geesten:res://modules/geesten/geesten.tscn \
##       --with=bestorming:res://modules/bestorming/bestorming.tscn --with=test:res://tests/bestorming_module.gd
##
## Prints BESTORMING PASS or BESTORMING FAIL and exits 0 or 1.

var _failed := false
var _phases: Array[String] = []
var _broken: Array[Dictionary] = []
var _spawned: Dictionary = {}


func _module_setup() -> void:
	ctx.bus.on(&"waves.phase", func(data: Dictionary) -> void: _phases.append("%s %d" % [data["phase"], data["wave"]]))
	ctx.bus.on(&"nest.broken", func(data: Dictionary) -> void: _broken.append(data))
	ctx.bus.on(&"mob.spawned", func(data: Dictionary) -> void:
		_spawned[data["kind"]] = int(_spawned.get(data["kind"], 0)) + 1)


func _module_start() -> void:
	_run()


func _run() -> void:
	var waves := ctx.service(&"waves")
	var mobs := ctx.service(&"mobs")
	await _wait(0.5)
	# Its files are of kinds this test does not depend on.
	var sortie := Golf.new()
	var file := GolfGroep.new()
	file.kind = "dwaallicht"
	file.count = 2
	file.interval = 0.2
	sortie.groups = [file] as Array[GolfGroep]
	var director: Node = waves
	director.set(&"sorties", [sortie] as Array[Golf])
	director.set(&"finale", sortie)
	director.set(&"sortie_seconds", 6.0)
	director.set(&"stagger_seconds", 1.0)
	director.set(&"rest_seconds", 2.0)
	await _wait(0.1)  # it counts from the next tick

	_check(waves.kind() == &"bestorming" and waves.wave_count() == 3, "two nests and a heart: %d" % waves.wave_count())
	var targets: Array = waves.targets()
	_check(targets.size() == 3 and targets[2]["heart"] and not targets[2]["open"], "the heart comes last and is shut")
	_check(targets.all(func(t: Dictionary) -> bool: return float(t["hp"]) > 0.0), "all of them stand")
	_check(waves.phase() == &"wacht" and mobs.alive_count() == 3, "nothing happens yet (%d alive)" % mobs.alive_count())
	_check(waves.lives_words()["many"] == "vaten", "what is kept: %s" % waves.lives_words())

	mobs.damage(_mob(waves, 0), 1.0, 1, &"bal")
	await _wait(3.0)
	_check(waves.phase() == &"vloed", "the first hit begins it: %s" % [_phases])
	_check(int(_spawned.get("dwaallicht", 0)) >= 4, "both nests send files: %s" % _spawned)

	mobs.damage(_mob(waves, 0), 99999.0, 1, &"bal")
	await _wait(0.3)
	_check(_broken.size() == 1 and _broken[0]["left"] == 2, "a nest breaks: %s" % [_broken])
	_check(waves.phase() == &"eb" and waves.wave() == 2 and waves.seconds_left() > 1.0, "and there is a rest")
	waves.request_next()
	await _wait(0.2)
	_check(waves.phase() == &"vloed", "which can be cut short")
	mobs.damage(_mob(waves, 1), 99999.0, 1, &"bal")
	await _wait(0.2)
	_check(waves.targets()[2]["open"], "with the others gone the heart opens")
	await _wait(2.5)
	_check(waves.phase() == &"vloed" and waves.wave() == 3, "the last act: %s" % [_phases])
	mobs.damage(_mob(waves, 2), 99999.0, 1, &"bal")
	await _wait(0.3)
	_check(waves.phase() == &"gewonnen" and mobs.alive_count() == 0, "breaking the heart wins, and the roads are empty (%d)" % mobs.alive_count())

	waves.request_restart()
	await _wait(0.5)
	_check(waves.phase() == &"wacht" and mobs.alive_count() == 3 and not waves.targets()[0]["down"], "starting over puts them back")
	waves.request_next()
	await _wait(0.5)
	ctx.bus.emit(&"mob.leaked", {"id": 999, "kind": "dwaallicht", "pos": Vector3.ZERO, "steals": 3})
	await _wait(0.2)
	_check(waves.lives() == waves.lives_max() - 3, "what gets through takes lives (%d)" % waves.lives())
	ctx.bus.emit(&"mob.leaked", {"id": 998, "kind": "dwaallicht", "pos": Vector3.ZERO, "steals": 99})
	await _wait(0.2)
	_check(waves.phase() == &"verloren" and waves.lives() == 0, "and none left is lost")
	print("BESTORMING %s" % ("FAIL" if _failed else "PASS"))
	get_tree().quit(1 if _failed else 0)


func _mob(waves: Object, index: int) -> int:
	return waves.targets()[index]["id"]


func _wait(seconds: float) -> void:
	for tick in int(seconds * Engine.physics_ticks_per_second):
		await get_tree().physics_frame


func _check(good: bool, what: String) -> void:
	print("[bestorming] %s %s" % ["ok  " if good else "FAIL", what])
	if not good:
		_failed = true
