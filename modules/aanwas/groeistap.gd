class_name Groeistap
extends Resource
## One step on a path of the aanwas module. A player who takes it keeps what
## it grants for the rest of the match, on top of the steps before it.

## What the player reads.
@export var label := ""
## Exactly what the player gets, in plain Dutch.
@export_multiline var description := ""
## What the step grants through the "mods" service, as key -> bonus.
@export var mods: Dictionary = {}
