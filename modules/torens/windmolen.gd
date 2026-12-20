extends "res://modules/torens/toren.gd"
## The windmill. Its sails turn lazily; every few seconds, when spirits are in
## reach, it winds up and lets go a gust that pushes every spirit in reach back
## down the road and slows them a moment. It holds them where the other towers
## can work on them.
##
## Nodes, besides Vorm and Basis:
##   Wieken   the sails, at the hub; they spin around their own Z axis

@export_group("Gust")
## Seconds between gusts, before bonuses (tempo).
@export_range(0.2, 60.0, 0.1) var interval := 3.0
## Metres every spirit in reach is pushed back down the road, before the
## kind's .kracht bonus. Heavy spirits resist (the mobs module decides).
@export_range(0.0, 50.0, 0.1) var push_metres := 5.0
## Damage the gust deals to every spirit in reach, before bonuses (schade).
@export var damage := 2.0
## Seconds the sails wind up before the gust lets go.
@export_range(0.0, 5.0, 0.05) var windup_seconds := 0.6
## Speed factor for spirits caught in a gust (1 is none). The strongest slow
## wins, so an icicle's chill still counts.
@export_range(0.05, 1.0, 0.01) var gust_slow_factor := 0.8
## How long that slow lasts, in seconds.
@export_range(0.0, 10.0, 0.1) var gust_slow_seconds := 1.0

@export_group("Sails")
## Turning speed while idle, in radians per second.
@export_range(0.0, 10.0, 0.05) var idle_spin := 0.7
## Turning speed when the gust lets go.
@export_range(0.0, 60.0, 0.5) var gust_spin := 14.0
## How quickly the sails settle back to idle after a gust (per second).
@export_range(0.1, 10.0, 0.1) var spin_settle := 1.2

@export_group("Wind lines")
## How many streaks fly out with a gust.
@export_range(0, 64) var streaks := 22
## Seconds the burst takes to reach the edge of the reach.
@export_range(0.1, 3.0, 0.05) var burst_seconds := 0.55
## Colour of the streaks and the ring.
@export var wind_color := Color(0.96, 0.93, 0.84, 0.75)

var _cooldown := 1.0
var _spin := 0.0
var _windup_left := -1.0

@onready var _sails: Node3D = get_node_or_null(^"Wieken")


func _on_finished() -> void:
	_spin = idle_spin
	_cooldown = 0.5


func _work(delta: float) -> void:
	if _windup_left > 0.0:
		_windup_left -= delta
		var wound := 1.0 - clampf(_windup_left / maxf(windup_seconds, 0.01), 0.0, 1.0)
		_spin = lerpf(_spin, idle_spin + (gust_spin * 0.5) * wound, 1.0 - exp(-6.0 * delta))
		if _windup_left <= 0.0:
			_gust()
	else:
		_spin = lerpf(_spin, idle_spin, 1.0 - exp(-spin_settle * delta))
	if _sails != null:
		_sails.rotate_object_local(Vector3.BACK, -_spin * delta)

	if not is_host() or _windup_left > 0.0:
		return
	_cooldown = maxf(_cooldown - delta * stat("tempo", 1.0), -delta)
	if _cooldown > 0.0:
		return
	var service := mobs()
	if service == null:
		return
	var caught: Array = service.in_range(ground_point(), reach())
	if caught.is_empty():
		return
	_cooldown += interval
	torens.host_act(self, -1, windup_seconds)


func play_act(_target: int, _target_pos: Vector3, delay: float) -> void:
	_windup_left = maxf(delay, 0.001)


func _gust() -> void:
	_windup_left = -1.0
	_spin = gust_spin
	var radius := reach()
	torens.announce_fired(self, ground_point())
	if is_host():
		var service := mobs()
		if service != null:
			var metres := push_metres * maxf(1.0 + torens.kind_bonus(self, "kracht"), 0.0)
			var hurt := stat("schade", damage)
			for id: int in service.in_range(ground_point(), radius):
				if service.has_method("push"):
					service.push(id, metres, builder)
				if gust_slow_factor < 1.0 and service.has_method("slow"):
					service.slow(id, gust_slow_factor, gust_slow_seconds)
				if hurt > 0.0:
					torens.host_damage(self, id, hurt)
	if not headless():
		_burst(radius)


## Streaks flying out from the mill to the edge of its reach, and a ring on
## the ground that goes with them.
func _burst(radius: float) -> void:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = wind_color
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var holder := Node3D.new()
	holder.top_level = true
	holder.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(holder)
	holder.global_transform = Transform3D(Basis.IDENTITY, ground_point())
	var tween := holder.create_tween()
	tween.set_parallel(true)
	var streak_mesh := BoxMesh.new()
	streak_mesh.size = Vector3(0.14, 0.06, 1.0)
	for index in streaks:
		var angle := TAU * (float(index) + randf() * 0.6) / float(maxi(streaks, 1))
		var out := Vector3(sin(angle), 0.0, cos(angle))
		var y := randf_range(0.5, 2.6)
		var streak := MeshInstance3D.new()
		streak.mesh = streak_mesh
		streak.material_override = material
		streak.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(streak)
		var start := out * randf_range(0.8, 1.6) + Vector3.UP * y
		var finish := out * radius * randf_range(0.85, 1.05) + Vector3.UP * (y * 0.7)
		streak.position = start
		streak.basis = Basis.looking_at(out, Vector3.UP, true)
		streak.scale = Vector3(1, 1, 0.6)
		var seconds := burst_seconds * randf_range(0.85, 1.15)
		tween.tween_property(streak, "position", finish, seconds).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tween.tween_property(streak, "scale", Vector3(1, 1, randf_range(2.0, 3.2)), seconds * 0.5)
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.92
	torus.outer_radius = 1.0
	torus.rings = 48
	torus.ring_segments = 4
	ring.mesh = torus
	ring.material_override = material
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position = Vector3.UP * 0.15
	ring.scale = Vector3(1.0, 0.3, 1.0)
	holder.add_child(ring)
	tween.tween_property(ring, "scale", Vector3(radius, 0.3, radius), burst_seconds).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tween.tween_property(material, "albedo_color:a", 0.0, burst_seconds * 1.3).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(holder.queue_free)
