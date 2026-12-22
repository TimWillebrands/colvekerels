extends "res://core/module.gd"
## Makes a chapter short, to see how one ends without playing six waves: its
## waves become one of a single dwaallicht, which walks the road unhindered and
## takes a cheese, so the chapter is won with 19 of 20. Time runs faster while
## it walks. Everything else is the real thing. For a driven run:
##
##   --with=kort:res://tests/veldtocht_kort.gd

const Golf := preload("res://modules/golven/golf.gd")
const Groep := preload("res://modules/golven/golf_groep.gd")
const FASTER := 6.0


func _module_setup() -> void:
	Engine.time_scale = 1.0
	ctx.bus.on(&"waves.phase", func(data: Dictionary) -> void:
		Engine.time_scale = FASTER if str(data["phase"]) == "vloed" else 1.0)
	var waves := ctx.service(&"waves")
	if waves == null:
		return
	var file := Groep.new()
	file.kind = "dwaallicht"
	file.count = 1
	var wave := Golf.new()
	wave.label = "Een verdwaald licht"
	wave.groups.assign([file])
	waves.waves.assign([wave])
