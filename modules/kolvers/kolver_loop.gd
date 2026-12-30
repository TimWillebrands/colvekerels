class_name KolverLoop
extends Resource
## How a kolver runs, jumps and crouches, how big it is, and where its eyes and its
## camera are. kolver_loop.tres is ours; `lopen/` has those of older games to try.
## The core reads the numbers above "View" by their names (slarp/kolver/), each tick,
## so a change in a running game counts at once.

@export_group("Jump")
## How fast it falls, in metres per second each second. Lower floats more.
@export_range(1.0, 60.0, 0.1) var gravity := 18.0
## How high a jump from standing gets, in metres.
@export_range(0.0, 5.0, 0.001) var jump_height := 1.174
## Holding the jump key jumps again at once after each landing.
@export var enable_bhop := true
## With this off, holding the key still jumps only once.
@export var bhop_buffered_jump := true

@export_group("Ground")
## Run speed, in metres per second.
@export_range(0.0, 30.0, 0.01) var max_speed := 7.0
## How quickly it reaches that: a higher number is quicker (sv_accelerate).
@export_range(0.0, 30.0, 0.1) var acceleration := 10.0
## How quickly it stops (sv_friction).
@export_range(0.0, 30.0, 0.1) var friction := 6.0
## Below this speed friction brakes as if it went this fast, or it would creep on.
@export_range(0.0, 10.0, 0.01) var stop_speed := 2.0
## What the crouch key and the sprint key do to the run speed.
@export_range(0.1, 1.0, 0.01) var crouch_speed_modifier := 0.4
@export_range(1.0, 3.0, 0.01) var sprint_speed_modifier := 1.4

@export_group("Air")
## How hard it can steer in the air. From 100 on it gains speed by turning, as in
## Quake and Source.
@export_range(0.0, 200.0, 0.1) var air_acceleration := 12.0
## The most speed that steering gives in the direction it steers, in metres per
## second. A small number is what makes air strafing work.
@export_range(0.0, 10.0, 0.001) var max_air_speed := 0.762
## No faster than this along any axis, when `enforce_max_velocity` is on.
@export_range(1.0, 200.0, 0.1) var max_velocity := 88.9
@export var enforce_max_velocity := false

@export_group("Slopes")
## A slope this steep or steeper it slides off instead of standing on it.
@export_range(0.0, 89.0, 0.5, "radians_as_degrees") var ramp_angle_threshold := deg_to_rad(45.0)
## Steeper than this it cannot stand at all.
@export_range(0.0, 89.0, 0.5, "radians_as_degrees") var max_floor_angle := deg_to_rad(50.0)
## It surfs on slopes: steering takes it along them. With this off a slope is a
## floor or a wall.
@export var enable_surf := true

@export_group("Body")
## In metres.
@export_range(0.5, 3.0, 0.01) var stand_height := 1.8
@export_range(0.3, 3.0, 0.01) var crouch_height := 0.9
@export_range(0.2, 2.0, 0.01) var width := 0.7
## The highest step it climbs without a jump.
@export_range(0.0, 1.5, 0.01) var step_height := 0.55

@export_group("View")
## How high its eyes are above its feet.
@export_range(0.2, 3.0, 0.01) var standing_view_offset := 1.5
@export_range(0.2, 3.0, 0.01) var crouch_view_offset := 0.75
## How fast the eyes go down to a crouch and up again, in metres per second. 0 is at
## once.
@export_range(0.0, 30.0, 0.1) var crouch_smoothing_speed := 7.5
@export_range(0.0, 30.0, 0.1) var uncrouch_smoothing_speed := 7.5
## The eyes and the figure follow the feet smoothly over steps.
@export var smooth_vertical_step := true
## How fast they do so for who hardly moves; else it goes with the run.
@export_range(0.5, 20.0, 0.01) var step_smoothing_speed := 3.81
## How far the camera is behind the shoulder. 0 looks out of the eyes.
@export_range(0.0, 20.0, 0.1) var third_person_distance := 4.5
