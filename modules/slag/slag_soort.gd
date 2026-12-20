class_name SlagSoort
extends Resource
## One kind of stroke. The stroke module holds a list of these; add, remove
## or change them in the inspector.

## What code and other players' games call it. Keep it short and stable.
@export var id := "drijf"
## What the player reads.
@export var label := "Drijfslag"
## How steeply the ball leaves, in degrees above the ground.
@export_range(0.0, 80.0, 1.0) var loft_deg := 10.0
## Ball speed in m/s at the weakest and at the fullest wind-up.
@export var min_speed := 8.0
@export var max_speed := 48.0
## 1 is topspin (runs on), 0 is none, -1 is backspin (bites and stops).
@export_range(-1.0, 1.0, 0.05) var spin := 0.0
