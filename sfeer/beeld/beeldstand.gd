class_name Beeldstand
extends Resource
## How much the picture may cost: one of the settings behind the button Beeld
## in the start menu. `beeld.gd` lays it over the hour of a level.

## The name in the menu.
@export var title := ""
## Draw the world with the lantern, our own renderer (`sfeer/toverlantaarn/`).
## Of what is below it takes only `sharpness`, `most_lines`, `most_time`, `least_lines` and
## `worst_time`; the rest is for a computer that cannot use it, where Godot draws.
@export var lantern := false
## Fires and spirits near the camera that throw shadows; the rest only shine.
## Every light that does draws the world around it again, up to six times.
@export_range(0, 24) var shadows := 5
## The nearest fires whose flame wanders, so their shadows move. A shadow that
## holds still is kept from one frame to the next, a moving one is not.
@export_range(0, 24) var moving_shadows := 2
## How soft the edges of shadows are drawn.
@export_enum("Hard:0", "Very low:1", "Low:2", "Medium:3", "High:4", "Ultra:5") var shadow_softness := 3
## Light thrown back by the world (SDFGI). It also keeps the light of the sky
## out of rooms.
@export var bounce_light := true
## Works that light out for a quarter of the pixels, and follows a change in
## the light more slowly.
@export var bounce_light_coarse := false
## The share of the hour's light from everywhere. Without the bounce light it
## comes through walls, so then it has to be less.
@export_range(0.0, 4.0, 0.05) var ambient_factor := 1.0
## Light thrown back between things close together (SSIL).
@export var near_bounce_light := true
## The shade where things meet (SSAO).
@export var contact_shade := true
## The mist in which light makes shafts and halos.
@export var mist := true
## Boxes across and deep in which that mist is worked out.
@export_range(32, 192, 16) var mist_boxes := 128
## What is wet mirrors the light around it (SSR).
@export var wet_mirrors := true
@export_enum("Off:0", "2x:1", "4x:2", "8x:3") var edge_smoothing := 1
## The share of the window's pixels the world is drawn in. The HUD is always
## drawn in full.
@export_range(0.4, 1.0, 0.05) var sharpness := 1.0
## The world is never drawn in more lines than this, so a 4K screen does not
## cost four times as much as an ordinary one.
@export_range(480, 4320, 10) var most_lines := 2160
## Dynamic resolution of the lantern: the GPU milliseconds that a frame may take. When it takes
## more, the lantern first traces fewer rays and then renders the world in fewer lines, and in
## more again when there is time left. 0 turns that off. `sharpness` and `most_lines` are the
## maximum either way.
@export_range(0.0, 50.0, 0.5) var most_time := 0.0
## The fewest lines that still look good. The dynamic resolution goes below it, down to 360,
## only when a frame would take the GPU more than `worst_time` milliseconds.
@export_range(360, 2160, 8) var least_lines := 720
## The GPU milliseconds above which the picture may go below `least_lines`.
@export_range(0.0, 100.0, 0.5) var worst_time := 24.0
## Metres from the camera to which the sun or moon throws shadows.
@export_range(20.0, 300.0, 5.0) var sun_shadow_distance := 140.0
