extends "res://core/module.gd"
## The test course, built from boxes in code and identical on every peer.
## A dike to tee off from, a ramp down, one long lane with kerbs and a kicker,
## houses with lit windows along it, and a tower with a door at the far end.
##
## Service "arena": spawn_point(index) -> Vector3.

const Layers = preload("res://core/layers.gd")

const GRASS := Color("4d7340")
const CLAY := Color("9a7b5a")
const PEAT := Color("5a4636")
const BRICK := Color("8c4a3a")
const PLASTER := Color("d8cdb4")
const ROOF := Color("26262b")
const STONE := Color("7d7f85")
const AMBER := Color("ffb84d")

const LANE_HALF_WIDTH := 6.0

var _course: StaticBody3D
var _materials: Dictionary = {}


func _module_setup() -> void:
	_course = StaticBody3D.new()
	_course.name = "Course"
	_course.collision_layer = Layers.WORLD
	_course.collision_mask = 0
	add_child(_course)
	_build_ground()
	_build_dike()
	_build_lane()
	_build_houses()
	_build_tower()
	if not ctx.headless:
		_build_sky()
	ctx.provide(&"arena", self)


func spawn_point(index: int) -> Vector3:
	var slot := index % 6
	return Vector3(-5.0 + slot * 2.0, 2.3, 9.0)


func _build_ground() -> void:
	_box(Vector3(0, -0.5, -110), Vector3(240, 1, 300), GRASS)
	# Boundary walls keep balls and kolvers on the course.
	_box(Vector3(0, 2, 40.5), Vector3(242, 5, 1), PEAT)
	_box(Vector3(0, 2, -260.5), Vector3(242, 5, 1), PEAT)
	_box(Vector3(120.5, 2, -110), Vector3(1, 5, 300), PEAT)
	_box(Vector3(-120.5, 2, -110), Vector3(1, 5, 300), PEAT)


func _build_dike() -> void:
	# The tee: a dike two metres high, with a ramp down to the lane.
	_box(Vector3(0, 1, 9), Vector3(30, 2, 10), PEAT)
	var slope := atan2(2.0, 8.0)
	var ramp_center := Vector3(0, 1.0 - 0.2 * cos(slope), 0.2 * sin(slope))
	_box(ramp_center, Vector3(12, 0.4, sqrt(68.0)), CLAY, -slope)


func _build_lane() -> void:
	# The lane runs down -Z. The strip is paint; the kerbs are solid.
	_box(Vector3(0, 0.01, -77), Vector3(LANE_HALF_WIDTH * 2.0, 0.02, 146), CLAY, 0.0, false)
	_box(Vector3(LANE_HALF_WIDTH + 0.5, 0.3, -77), Vector3(1, 0.6, 146), STONE)
	_box(Vector3(-LANE_HALF_WIDTH - 0.5, 0.3, -77), Vector3(1, 0.6, 146), STONE)
	# A kicker on the right half of the lane, rising toward -Z.
	var slope := atan2(1.0, 4.0)
	var kicker_center := Vector3(3, 0.5 - 0.15 * cos(slope), -70.0 - 0.15 * sin(slope))
	_box(kicker_center, Vector3(4, 0.3, sqrt(17.0)), STONE, slope)


func _build_houses() -> void:
	var index := 0
	for z: float in [-20.0, -45.0, -70.0, -95.0, -120.0]:
		_house(Vector3(14, 0, z), -1.0, BRICK if index % 2 == 0 else PLASTER)
		_house(Vector3(-14, 0, z - 12.0), 1.0, PLASTER if index % 2 == 0 else BRICK)
		index += 1


## A house of boxes: walls, a stepped gable roof and lit windows on the side
## that faces the lane (`facing` is the X direction toward the lane).
func _house(base: Vector3, facing: float, wall: Color) -> void:
	var size := Vector3(8, 5, 6)
	_box(base + Vector3(0, size.y * 0.5, 0), size, wall)
	var step_width := size.x + 0.6
	var step_y := size.y
	while step_width > 1.0:
		_box(base + Vector3(0, step_y + 0.45, 0), Vector3(step_width, 0.9, size.z + 0.6), ROOF)
		step_width -= 2.4
		step_y += 0.9
	var face_x := base.x + facing * (size.x * 0.5 + 0.03)
	for floor_y: float in [1.4, 3.6]:
		for offset_z: float in [-1.5, 1.5]:
			_box(Vector3(face_x, floor_y, base.z + offset_z), Vector3(0.08, 1.1, 0.9), AMBER, 0.0, false, true)


func _build_tower() -> void:
	# A hollow tower at the end of the lane. Its door faces the tee.
	var center := Vector3(0, 0, -143)
	var height := 10.0
	_box(center + Vector3(0, height * 0.5, -2.5), Vector3(6, height, 1), STONE)  # back
	_box(center + Vector3(-2.5, height * 0.5, 0), Vector3(1, height, 4), STONE)  # left
	_box(center + Vector3(2.5, height * 0.5, 0), Vector3(1, height, 4), STONE)   # right
	_box(center + Vector3(-2.0, height * 0.5, 2.5), Vector3(2, height, 1), STONE)  # front, left of door
	_box(center + Vector3(2.0, height * 0.5, 2.5), Vector3(2, height, 1), STONE)   # front, right of door
	_box(center + Vector3(0, 2.5 + (height - 2.5) * 0.5, 2.5), Vector3(2, height - 2.5, 1), STONE)  # lintel
	_box(center + Vector3(0, height + 0.5, 0), Vector3(7, 1, 7), ROOF)
	_box(center + Vector3(0, 1.2, -1.9), Vector3(3.5, 2.2, 0.1), AMBER, 0.0, false, true)  # the glow in the door


func _build_sky() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("32486b")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("8fa3c8")
	environment.ambient_light_energy = 0.7
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.glow_enabled = true
	environment.fog_enabled = true
	environment.fog_light_color = Color("3b5278")
	environment.fog_density = 0.004
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-24, 140, 0)
	sun.light_color = Color("ffd2a0")
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	add_child(sun)


## One box of the course. `tilt` rotates it around X, for ramps.
func _box(center: Vector3, size: Vector3, color: Color, tilt: float = 0.0, solid: bool = true, emissive: bool = false) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.material_override = _material(color, emissive)
	visual.position = center
	visual.rotation.x = tilt
	_course.add_child(visual)
	if solid:
		var box := BoxShape3D.new()
		box.size = size
		var shape := CollisionShape3D.new()
		shape.shape = box
		shape.position = center
		shape.rotation.x = tilt
		_course.add_child(shape)


func _material(color: Color, emissive: bool) -> StandardMaterial3D:
	var key := "%s/%s" % [color.to_html(), emissive]
	if _materials.has(key):
		return _materials[key]
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.9
	if emissive:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = 2.5
	_materials[key] = material
	return material
