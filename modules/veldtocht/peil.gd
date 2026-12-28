@tool
class_name Peil
extends Resource
## How high the water stands: one difficulty a campaign can be played at.

## A short name nobody sees.
@export var id := ""
@export var label := ""
## One line for whoever chooses.
@export var line := ""
## How tough every spirit is, against the ordinary.
@export_range(0.1, 5.0, 0.05) var hardness := 1.0
