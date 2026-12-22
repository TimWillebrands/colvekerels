extends "res://modules/bouwsels/bouwstuk.gd"
## One level of ladder. It hangs from a deck's edge, a ridge's end or the
## lower end of the ladder above, and has no solid collision. The local
## kolver in its `Klim` area takes hold and climbs when it walks or pushes
## toward the ladder, or when it is in the air looking at it (stepping backward
## off the edge above, to climb down). The bouwsels module starts the climb and
## klim.gd carries the kolver. Ladders hung one under the other climb as one.
## Change the numbers in ladder.tscn.
##
## `Klim` lies on the WORLD layer, so a look at the ladder finds it (to remove
## it with X). Only areas are tested against it there; nothing bumps into it.

## Metres from the foot of a ladder to its top: one deck level. Matches the
## model and the sockets.
const HEIGHT := 1.0

@export_group("Climb")
## Metres per second up while forward is held.
@export_range(0.5, 10.0, 0.1) var climb_speed := 2.5
## Metres per second down while back is held.
@export_range(0.5, 10.0, 0.1) var descend_speed := 3.0
## A kolver in the Klim area takes hold when it moves toward the ladder at
## least this fast, in metres per second. Keep it under the bog's wade. Pushing
## at the ladder takes hold at any speed.
@export_range(0.0, 3.0, 0.05) var grab_speed := 0.2
## Metres in front of the ladder where the feet are held while climbing.
@export_range(0.35, 0.7, 0.01) var hold_distance := 0.45
## Metres per second at which the climber is drawn to the middle of the
## ladder and to hold_distance.
@export_range(0.5, 10.0, 0.1) var pull_speed := 3.0
## Metres below the foot of the lowest ladder the feet may go while back is
## held. Further down the kolver lets go and drops.
@export_range(0.0, 2.0, 0.05) var hang_below := 0.9

@export_group("Over the top")
## At the top, the feet rise this many metres above the ladder's top before
## the kolver steps over, so it clears the edge.
@export_range(0.02, 0.5, 0.01) var over_height := 0.1
## How far past the ladder, onto the deck, the step over the top carries the
## feet, in metres.
@export_range(0.3, 1.5, 0.05) var over_distance := 0.5

@export_group("Letting go")
## Jump lets go: speed away from the ladder, in metres per second.
@export_range(0.0, 10.0, 0.1) var release_away := 3.0
## Jump lets go: speed up, in metres per second.
@export_range(0.0, 10.0, 0.1) var release_up := 3.0
## Seconds before the same kolver may take hold of a ladder again.
@export_range(0.0, 3.0, 0.05) var regrab_seconds := 0.4


func setup(id_in_set: int, second: Variant) -> void:
	super(id_in_set, second)
	var klim := get_node_or_null(^"Klim")
	if klim != null:
		klim.set_meta(&"structure_id", id_in_set)
