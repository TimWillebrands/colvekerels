class_name GolfGroep
extends Resource
## One file of spirits within a wave: so many of one kind, one after another
## with a steady gap, so a good drive down the road bowls several at once.

## The kind of spirit, as the mobs service names it (e.g. "kaasdief").
@export var kind := "kaasdief"
## How many come, for one player. More players bring more (see the module).
@export_range(1, 200) var count := 6
## Seconds between one spirit and the next in this file.
@export_range(0.1, 30.0, 0.1) var interval := 1.5
## Seconds after the flood begins before the first of this file appears.
@export_range(0.0, 300.0, 0.5) var delay := 0.0
## Which road they take, when the level has more than one.
@export var lane := 0
