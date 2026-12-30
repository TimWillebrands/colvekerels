extends Node3D
## What a file gets that has no hour or no ground of its own, so that you can see and
## stand things in it: a quiet, even light, and a floor. It is no part of the file.

const Palet = preload("res://sfeer/palet.gd")

const WIDE := 60.0

var _light: Node3D
var _floor: StaticBody3D


func show_light(on: bool) -> void:
	if on and _light == null:
		_light = Node3D.new()
		var air := Environment.new()
		air.background_mode = Environment.BG_COLOR
		air.background_color = Palet.TEER.lerp(Palet.LEI, 0.45)
		air.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		air.ambient_light_color = Palet.OCHTENDGRIJS
		air.ambient_light_energy = 0.7
		air.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		air.ssao_enabled = true
		var around := WorldEnvironment.new()
		around.environment = air
		_light.add_child(around)
		var lamp := DirectionalLight3D.new()
		lamp.rotation_degrees = Vector3(-46.0, 38.0, 0.0)
		lamp.light_color = Palet.PERKAMENT
		lamp.light_energy = 1.1
		lamp.shadow_enabled = true
		lamp.directional_shadow_max_distance = 90.0
		_light.add_child(lamp)
		add_child(_light)
	elif not on and _light != null:
		remove_child(_light)
		_light.queue_free()
		_light = null


func show_floor(on: bool) -> void:
	if on and _floor == null:
		_floor = StaticBody3D.new()
		var paint := StandardMaterial3D.new()
		paint.albedo_color = Palet.VEEN.lerp(Palet.LEI, 0.5)
		paint.roughness = 1.0
		var sheet := PlaneMesh.new()
		sheet.size = Vector2.ONE * WIDE
		sheet.material = paint
		var seen := MeshInstance3D.new()
		seen.mesh = sheet
		_floor.add_child(seen)
		var box := BoxShape3D.new()
		box.size = Vector3(WIDE, 1.0, WIDE)
		var solid := CollisionShape3D.new()
		solid.shape = box
		solid.position.y = -0.5
		_floor.add_child(solid)
		_floor.position.y = -0.01
		add_child(_floor)
	elif not on and _floor != null:
		remove_child(_floor)
		_floor.queue_free()
		_floor = null
